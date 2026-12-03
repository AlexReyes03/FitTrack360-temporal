import { jest } from '@jest/globals';
import { Logger } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { Notification, NotificationType, Prisma } from '@prisma/client';
import {
  NOTIFICATION_DISPATCH_HOOK,
  NotificationDispatchHook,
  NotificationEventsService,
} from '../../src/notifications/notification-events.service';
import { NotificationsService } from '../../src/notifications/notifications.service';
import { PrismaService } from '../../src/prisma/prisma.service';

interface StoredDevice {
  id: string;
  userId: string;
  deviceLabel: string | null;
  lastSeenAt: Date;
}

function createNotificationsFakeStore() {
  const notifications: Notification[] = [];
  const devices: StoredDevice[] = [];

  const prisma = {
    notification: {
      create: ({
        data,
      }: {
        data: {
          userId: string;
          type: NotificationType;
          title: string;
          body: string;
          isRead: boolean;
          targetRoute: string | null;
          metadata?: Prisma.InputJsonValue;
          dedupeKey?: string | null;
        };
      }) => {
        const dedupeKey = data.dedupeKey ?? null;
        if (
          dedupeKey !== null &&
          notifications.some(
            (n) =>
              n.userId === data.userId &&
              n.type === data.type &&
              n.dedupeKey === dedupeKey,
          )
        ) {
          return Promise.reject(
            new Prisma.PrismaClientKnownRequestError(
              'Unique constraint failed on the fields: (`userId`,`type`,`dedupeKey`)',
              { code: 'P2002', clientVersion: 'test' },
            ),
          );
        }
        const row: Notification = {
          id: `notif-${notifications.length + 1}`,
          userId: data.userId,
          type: data.type,
          title: data.title,
          body: data.body,
          isRead: data.isRead,
          readAt: null,
          targetRoute: data.targetRoute,
          metadata: (data.metadata ?? null) as Prisma.JsonValue,
          dedupeKey,
          createdAt: new Date(),
        };
        notifications.push(row);
        return Promise.resolve(row);
      },
      findMany: ({
        where,
      }: {
        where: {
          userId: string;
          type?: NotificationType;
          createdAt?: { gte?: Date };
        };
      }) =>
        Promise.resolve(
          notifications.filter((n) => {
            if (n.userId !== where.userId) return false;
            if (where.type && n.type !== where.type) return false;
            if (where.createdAt?.gte && n.createdAt < where.createdAt.gte) {
              return false;
            }
            return true;
          }),
        ),
    },
    deviceToken: {
      findFirst: ({
        where,
      }: {
        where: {
          userId: string;
          deviceLabel: string;
          lastSeenAt: { gte: Date };
        };
      }) =>
        Promise.resolve(
          devices.find(
            (d) =>
              d.userId === where.userId &&
              d.deviceLabel === where.deviceLabel &&
              d.lastSeenAt >= where.lastSeenAt.gte,
          ) ?? null,
        ),
    },
  };

  return { notifications, devices, prisma };
}

describe('NotificationEventsService (NOTIF-BE-02)', () => {
  let service: NotificationEventsService;
  let store: ReturnType<typeof createNotificationsFakeStore>;
  let dispatched: Notification[];

  beforeEach(async () => {
    store = createNotificationsFakeStore();
    dispatched = [];

    const hook: NotificationDispatchHook = {
      onNotificationCreated: (notification) => {
        dispatched.push(notification);
      },
    };

    const moduleRef = await Test.createTestingModule({
      providers: [
        NotificationsService,
        NotificationEventsService,
        { provide: PrismaService, useValue: store.prisma },
        { provide: NOTIFICATION_DISPATCH_HOOK, useValue: hook },
      ],
    }).compile();

    service = moduleRef.get(NotificationEventsService);
  });

  describe('disparador NEW_LOGIN', () => {
    it('persiste notificación in-app en español con isRead=false y targetRoute=/app/perfil', async () => {
      const created = await service.recordNewLoginIfNeeded('user-1', {
        userAgent: 'FitTrackApp/1.0 (Android 14; Pixel 8)',
        deviceLabel: 'Pixel 8 Personal',
      });

      expect(created).not.toBeNull();
      expect(created?.type).toBe(NotificationType.NEW_LOGIN);
      expect(created?.isRead).toBe(false);
      expect(created?.targetRoute).toBe('/app/perfil');
      expect(created?.title).toContain('inicio de sesión');
      expect(store.notifications).toHaveLength(1);

      // Verifica que no se filtre PII ni descriptores crudos en body o metadata.
      const serialized = JSON.stringify({
        title: created?.title,
        body: created?.body,
        metadata: created?.metadata,
      });
      expect(serialized).not.toContain('Pixel 8 Personal');
      expect(serialized).not.toContain('FitTrackApp/1.0');
      expect(serialized).not.toContain('Bearer');
      expect(serialized).not.toContain('@');
    });

    it('evita duplicar NEW_LOGIN dentro de la ventana de 24h para el mismo dispositivo', async () => {
      const first = await service.recordNewLoginIfNeeded('user-1', {
        deviceLabel: 'Pixel 8',
      });
      const second = await service.recordNewLoginIfNeeded('user-1', {
        deviceLabel: 'Pixel 8',
      });

      expect(first).not.toBeNull();
      expect(second).toBeNull();
      expect(store.notifications).toHaveLength(1);
    });

    it('genera alerta adicional cuando cambia el dispositivo en la ventana activa', async () => {
      await service.recordNewLoginIfNeeded('user-1', {
        deviceLabel: 'Pixel 8',
      });
      const otherDevice = await service.recordNewLoginIfNeeded('user-1', {
        deviceLabel: 'iPhone 16',
      });

      expect(otherDevice).not.toBeNull();
      expect(store.notifications).toHaveLength(2);
    });

    it('omite NEW_LOGIN si el dispositivo ya está activo en DeviceToken dentro de la ventana', async () => {
      store.devices.push({
        id: 'dev-1',
        userId: 'user-1',
        deviceLabel: 'Pixel 8',
        lastSeenAt: new Date(),
      });

      const created = await service.recordNewLoginIfNeeded('user-1', {
        deviceLabel: 'Pixel 8',
      });

      expect(created).toBeNull();
      expect(store.notifications).toHaveLength(0);
    });
  });

  describe('disparador PASSWORD_CHANGED', () => {
    it('persiste notificación en español apuntando a /app/perfil sin secretos ni PII', async () => {
      const created = await service.recordPasswordChanged('user-1');

      expect(created).not.toBeNull();
      expect(created?.type).toBe(NotificationType.PASSWORD_CHANGED);
      expect(created?.isRead).toBe(false);
      expect(created?.targetRoute).toBe('/app/perfil');
      expect(created?.title).toContain('Contraseña');

      const serialized = JSON.stringify({
        title: created?.title,
        body: created?.body,
        metadata: created?.metadata,
      });
      expect(serialized).not.toContain('hash');
      expect(serialized).not.toContain('token');
      expect(serialized).not.toContain('@');
    });
  });

  describe('disparador REMINDER por categoría', () => {
    it.each([
      ['workout', '/app/entrenamiento'],
      ['meals', '/app/nutricion'],
      ['biometrics', '/app/progreso'],
    ] as const)(
      'genera recordatorio de categoría %s con ruta %s y dedupeKey del día local',
      async (category, expectedRoute) => {
        const created = await service.recordDailyReminder(
          'user-1',
          category,
          '2026-11-28',
        );

        expect(created).not.toBeNull();
        expect(created?.type).toBe(NotificationType.REMINDER);
        expect(created?.isRead).toBe(false);
        expect(created?.targetRoute).toBe(expectedRoute);
        expect(created?.metadata).toMatchObject({
          event: 'daily_reminder',
          category,
          date: '2026-11-28',
          dedupeKey: `${category}:2026-11-28`,
        });
        expect(created?.dedupeKey).toBe(`${category}:2026-11-28`);
      },
    );

    it('AUD-10: si el recordatorio ya existe (P2002 de la carrera) lo trata como ya enviado, sin despachar ni avisar', async () => {
      const warn = jest
        .spyOn(Logger.prototype, 'warn')
        .mockImplementation(() => {});

      const first = await service.recordDailyReminder(
        'user-1',
        'workout',
        '2026-11-11',
      );
      const duplicate = await service.recordDailyReminder(
        'user-1',
        'workout',
        '2026-11-11',
      );
      await new Promise((resolve) => setImmediate(resolve));

      expect(first).not.toBeNull();
      expect(duplicate).toBeNull();
      expect(store.notifications).toHaveLength(1);
      expect(dispatched.map((n) => n.id)).toEqual([first?.id]);
      expect(warn).not.toHaveBeenCalled();
      warn.mockRestore();
    });

    it('AUD-10: otro error al persistir sí se registra como advertencia', async () => {
      const warn = jest
        .spyOn(Logger.prototype, 'warn')
        .mockImplementation(() => {});
      store.prisma.notification.create = () =>
        Promise.reject(new Error('db caída'));

      const created = await service.recordDailyReminder(
        'user-1',
        'meals',
        '2026-11-11',
      );

      expect(created).toBeNull();
      expect(warn).toHaveBeenCalledTimes(1);
      warn.mockRestore();
    });
  });

  describe('hook no bloqueante para NOTIF-BE-04 y tolerancia a fallos', () => {
    it('despacha al hook DI y a listeners registrados de forma asíncrona sin bloquear', async () => {
      const listenerCalls: string[] = [];
      const unsubscribe = service.registerDispatchListener((item) => {
        listenerCalls.push(item.id);
      });

      const created = await service.recordPasswordChanged('user-1');
      expect(created).not.toBeNull();

      // El despacho asíncrono ocurre en microtask, sin bloquear el retorno.
      await new Promise((resolve) => setImmediate(resolve));

      expect(dispatched).toHaveLength(1);
      expect(dispatched[0].id).toBe(created?.id);
      expect(listenerCalls).toEqual([created?.id]);

      unsubscribe();
    });

    it('encapsula fallos del hook BE-04 sin propagar excepciones', async () => {
      service.registerDispatchListener(() => {
        throw new Error('FCM caído');
      });

      const created = await service.recordPasswordChanged('user-1');
      await new Promise((resolve) => setImmediate(resolve));

      expect(created).not.toBeNull();
      expect(store.notifications).toHaveLength(1);
    });

    it('encapsula fallos de persistencia sin propagar excepciones', async () => {
      const failingPrisma = {
        notification: {
          create: () => Promise.reject(new Error('DB connection lost')),
          findMany: () => Promise.reject(new Error('DB connection lost')),
        },
        deviceToken: {
          findFirst: () => Promise.resolve(null),
        },
      };

      const moduleRef = await Test.createTestingModule({
        providers: [
          NotificationsService,
          NotificationEventsService,
          { provide: PrismaService, useValue: failingPrisma },
        ],
      }).compile();

      const resilientService = moduleRef.get(NotificationEventsService);

      await expect(
        resilientService.recordNewLoginIfNeeded('user-1'),
      ).resolves.toBeNull();
      await expect(
        resilientService.recordPasswordChanged('user-1'),
      ).resolves.toBeNull();
    });
  });
});
