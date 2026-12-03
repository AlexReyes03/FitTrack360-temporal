import { Injectable } from '@nestjs/common';
import { NotificationType } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  reminderDay,
  reminderDedupeKey,
  type ReminderCategory,
} from './domain/reminder-day';
import { NotificationEventsService } from './notification-events.service';

export const REMINDER_CATEGORIES: readonly ReminderCategory[] = [
  'workout',
  'meals',
  'biometrics',
] as const;

export interface DailyReminderRunSummary {
  /** Instante de referencia de la corrida (ISO). Cada usuario usa su día local. */
  referenceDate: string;
  evaluatedUsers: number;
  createdCount: number;
  createdByCategory: Record<ReminderCategory, number>;
}

/**
 * Servicio invocable de recordatorios diarios (NOTIF-BE-02.3).
 *
 * Cómo se ejecuta:
 * - En lote (ej. desde cron externo o tarea programada): `runDailyReminders(referenceDate?)`
 * - Para un usuario puntual: `runDailyRemindersForUser(userId, referenceDate?)`
 *
 * Reglas:
 * - Gate P3 estricto: solo dispara si `UserSettings.notificationsEnabled === true`.
 * - Día local (A-13, AUD-10): "hoy" es el día calendario del usuario según
 *   `UserSettings.utcOffsetMinutes`, calculado con la misma función que el
 *   dashboard. Sin desfase guardado se usa UTC.
 * - Deduplicación: máximo 1 recordatorio por categoría, usuario y día local.
 *   La garantiza el índice único `(userId, type, dedupeKey)`; si dos
 *   ejecuciones corren a la vez, la segunda recibe P2002 y lo cuenta como ya
 *   enviado.
 */
@Injectable()
export class NotificationRemindersService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly notificationEvents: NotificationEventsService,
  ) {}

  async runDailyReminders(
    referenceDate: Date = new Date(),
  ): Promise<DailyReminderRunSummary> {
    const optedInUsers = await this.prisma.userSettings.findMany({
      where: { notificationsEnabled: true },
      select: { userId: true, utcOffsetMinutes: true },
    });

    const createdByCategory: Record<ReminderCategory, number> = {
      workout: 0,
      meals: 0,
      biometrics: 0,
    };
    let createdCount = 0;

    for (const { userId, utcOffsetMinutes } of optedInUsers) {
      const triggered = await this.remindUser(
        userId,
        utcOffsetMinutes,
        referenceDate,
      );
      for (const category of triggered) {
        createdByCategory[category] += 1;
        createdCount += 1;
      }
    }

    return {
      referenceDate: referenceDate.toISOString(),
      evaluatedUsers: optedInUsers.length,
      createdCount,
      createdByCategory,
    };
  }

  async runDailyRemindersForUser(
    userId: string,
    referenceDate: Date = new Date(),
  ): Promise<ReminderCategory[]> {
    const settings = await this.prisma.userSettings.findUnique({
      where: { userId },
      select: { notificationsEnabled: true, utcOffsetMinutes: true },
    });
    if (settings?.notificationsEnabled !== true) {
      return [];
    }
    return this.remindUser(userId, settings.utcOffsetMinutes, referenceDate);
  }

  private async remindUser(
    userId: string,
    utcOffsetMinutes: number | null,
    referenceDate: Date,
  ): Promise<ReminderCategory[]> {
    const { date, start, end } = reminderDay(referenceDate, utcOffsetMinutes);

    const existingReminders = await this.prisma.notification.findMany({
      where: {
        userId,
        type: NotificationType.REMINDER,
        dedupeKey: {
          in: REMINDER_CATEGORIES.map((category) =>
            reminderDedupeKey(category, date),
          ),
        },
      },
      select: { dedupeKey: true },
    });
    const alreadySent = new Set(existingReminders.map((row) => row.dedupeKey));
    const candidates = REMINDER_CATEGORIES.filter(
      (category) => !alreadySent.has(reminderDedupeKey(category, date)),
    );
    if (candidates.length === 0) {
      return [];
    }

    const range = { gte: start, lt: end };
    const [workoutCount, mealCount, metricCount] = await Promise.all([
      candidates.includes('workout')
        ? this.prisma.workoutSession.count({
            where: { userId, startedAt: range },
          })
        : Promise.resolve(1),
      candidates.includes('meals')
        ? this.prisma.mealLog.count({ where: { userId, eatenAt: range } })
        : Promise.resolve(1),
      candidates.includes('biometrics')
        ? this.prisma.bodyMetric.count({
            where: { userId, measuredAt: range },
          })
        : Promise.resolve(1),
    ]);

    const pending: ReminderCategory[] = [];
    if (workoutCount === 0) pending.push('workout');
    if (mealCount === 0) pending.push('meals');
    if (metricCount === 0) pending.push('biometrics');

    const triggered: ReminderCategory[] = [];
    for (const category of pending) {
      const created = await this.notificationEvents.recordDailyReminder(
        userId,
        category,
        date,
      );
      if (created) {
        triggered.push(category);
      }
    }

    return triggered;
  }
}
