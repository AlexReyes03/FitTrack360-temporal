import { createHash } from 'node:crypto';
import { Inject, Injectable, Logger, Optional } from '@nestjs/common';
import { Notification, NotificationType, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  reminderDedupeKey,
  type ReminderCategory,
} from './domain/reminder-day';
import {
  CreateNotificationInput,
  NotificationsService,
} from './notifications.service';

export const NOTIFICATION_DISPATCH_HOOK = Symbol('NOTIFICATION_DISPATCH_HOOK');

export const NEW_LOGIN_WINDOW_HOURS = 24;

export interface NotificationDispatchHook {
  onNotificationCreated(notification: Notification): Promise<void> | void;
}

export type NotificationDispatchListener = (
  notification: Notification,
) => Promise<void> | void;

export interface LoginEventContext {
  userAgent?: string;
  deviceLabel?: string;
}

export type { ReminderCategory };

interface ReminderTemplate {
  title: string;
  body: string;
  targetRoute: string;
}

const REMINDER_TEMPLATES: Record<ReminderCategory, ReminderTemplate> = {
  workout: {
    title: 'Entrenamiento pendiente hoy',
    body: 'Aún no registras tu sesión de entrenamiento de hoy. ¡Mantén tu racha activa!',
    targetRoute: '/app/entrenamiento',
  },
  meals: {
    title: 'Registra tus comidas de hoy',
    body: 'Todavía no hay comidas registradas hoy. Lleva el control de tus macros diarios.',
    targetRoute: '/app/nutricion',
  },
  biometrics: {
    title: 'Check-in biométrico pendiente',
    body: 'Registra tus medidas corporales de hoy para seguir tu progreso.',
    targetRoute: '/app/progreso',
  },
};

function computeDeviceFingerprint(context?: LoginEventContext): string {
  const normalizedLabel = context?.deviceLabel?.trim().toLowerCase() ?? '';
  const normalizedAgent = context?.userAgent?.trim().toLowerCase() ?? '';
  const raw = normalizedLabel || normalizedAgent || 'default';
  return createHash('sha256').update(raw).digest('hex').slice(0, 16);
}

function readMetadataField(
  metadata: Prisma.JsonValue | null | undefined,
  key: string,
): string | null {
  if (!metadata || typeof metadata !== 'object' || Array.isArray(metadata)) {
    return null;
  }
  const value = (metadata as Record<string, unknown>)[key];
  return typeof value === 'string' ? value : null;
}

/**
 * Servicio generador de notificaciones in-app por eventos reales del backend.
 * Encapsula errores para nunca interrumpir flujos críticos y expone un hook
 * asíncrono no bloqueante para que NOTIF-BE-04 despache push FCM en paralelo.
 */
@Injectable()
export class NotificationEventsService {
  private readonly logger = new Logger(NotificationEventsService.name);
  private readonly listeners = new Set<NotificationDispatchListener>();

  constructor(
    private readonly notifications: NotificationsService,
    private readonly prisma: PrismaService,
    @Optional()
    @Inject(NOTIFICATION_DISPATCH_HOOK)
    private readonly dispatchHook?: NotificationDispatchHook,
  ) {}

  /**
   * Permite registrar listeners adicionales en tiempo de ejecución para
   * reaccionar a notificaciones recién persistidas sin bloquear el flujo.
   */
  registerDispatchListener(listener: NotificationDispatchListener): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  /**
   * Persiste una notificación de nuevo acceso/dispositivo si no se vio la
   * misma huella o dispositivo activo dentro de la ventana de 24 horas.
   */
  async recordNewLoginIfNeeded(
    userId: string,
    context?: LoginEventContext,
    now: Date = new Date(),
  ): Promise<Notification | null> {
    try {
      const deviceFingerprint = computeDeviceFingerprint(context);
      const windowStart = new Date(
        now.getTime() - NEW_LOGIN_WINDOW_HOURS * 60 * 60 * 1000,
      );

      const recentLogins = await this.prisma.notification.findMany({
        where: {
          userId,
          type: NotificationType.NEW_LOGIN,
          createdAt: { gte: windowStart },
        },
        select: { metadata: true },
      });

      const alreadyNotified = recentLogins.some(
        (row) =>
          readMetadataField(row.metadata, 'deviceFingerprint') ===
          deviceFingerprint,
      );
      if (alreadyNotified) {
        return null;
      }

      const trimmedLabel = context?.deviceLabel?.trim();
      if (trimmedLabel) {
        const knownDevice = await this.prisma.deviceToken.findFirst({
          where: {
            userId,
            deviceLabel: trimmedLabel,
            lastSeenAt: { gte: windowStart },
          },
          select: { id: true },
        });
        if (knownDevice) {
          return null;
        }
      }

      return await this.persistAndDispatch({
        userId,
        type: NotificationType.NEW_LOGIN,
        title: 'Nuevo inicio de sesión detectado',
        body: 'Se inició sesión en tu cuenta desde un dispositivo o acceso nuevo. Si no fuiste tú, revisa la seguridad de tu cuenta.',
        targetRoute: '/app/perfil',
        metadata: {
          event: 'new_login',
          deviceFingerprint,
          windowHours: NEW_LOGIN_WINDOW_HOURS,
        },
      });
    } catch {
      this.logger.warn(
        'No se pudo procesar la notificación de seguridad NEW_LOGIN',
      );
      return null;
    }
  }

  /**
   * Persiste una notificación de seguridad al confirmarse un cambio o
   * restablecimiento de contraseña.
   */
  async recordPasswordChanged(userId: string): Promise<Notification | null> {
    return this.persistAndDispatch({
      userId,
      type: NotificationType.PASSWORD_CHANGED,
      title: 'Contraseña actualizada',
      body: 'Tu contraseña se actualizó correctamente. Si no reconoces este cambio, protege tu cuenta de inmediato.',
      targetRoute: '/app/perfil',
      metadata: {
        event: 'password_changed',
      },
    });
  }

  /**
   * Persiste un recordatorio diario para la categoría y el día local del
   * usuario (A-13). La columna `dedupeKey` es única por usuario y tipo: si
   * otra ejecución ya lo creó, devuelve null sin despachar el push.
   */
  async recordDailyReminder(
    userId: string,
    category: ReminderCategory,
    localDateKey: string,
  ): Promise<Notification | null> {
    const template = REMINDER_TEMPLATES[category];
    const dedupeKey = reminderDedupeKey(category, localDateKey);
    return this.persistAndDispatch({
      userId,
      type: NotificationType.REMINDER,
      title: template.title,
      body: template.body,
      targetRoute: template.targetRoute,
      dedupeKey,
      metadata: {
        event: 'daily_reminder',
        category,
        date: localDateKey,
        dedupeKey,
      },
    });
  }

  private async persistAndDispatch(
    input: CreateNotificationInput,
  ): Promise<Notification | null> {
    try {
      const created = await this.notifications.create(input);
      this.dispatchNonBlocking(created);
      return created;
    } catch (error) {
      if (isUniqueViolation(error)) {
        // Carrera entre dos ejecuciones: la otra ya la creó (ya enviada).
        this.logger.debug(
          `Notificación de tipo ${input.type} ya registrada (dedupeKey)`,
        );
        return null;
      }
      this.logger.warn(
        `No se pudo persistir la notificación de tipo ${input.type}`,
      );
      return null;
    }
  }

  private dispatchNonBlocking(notification: Notification): void {
    const callbacks: NotificationDispatchListener[] = [];
    if (this.dispatchHook) {
      callbacks.push((item) => this.dispatchHook!.onNotificationCreated(item));
    }
    for (const listener of this.listeners) {
      callbacks.push(listener);
    }

    for (const callback of callbacks) {
      void Promise.resolve()
        .then(() => callback(notification))
        .catch(() => {
          this.logger.warn(
            `Fallo en hook de despacho para notificación de tipo ${notification.type}`,
          );
        });
    }
  }
}

function isUniqueViolation(error: unknown): boolean {
  return (
    error instanceof Prisma.PrismaClientKnownRequestError &&
    error.code === 'P2002'
  );
}
