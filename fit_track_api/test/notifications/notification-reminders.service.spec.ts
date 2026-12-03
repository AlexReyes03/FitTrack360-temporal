import { Test } from '@nestjs/testing';
import { Notification, NotificationType, Prisma } from '@prisma/client';
import { NotificationEventsService } from '../../src/notifications/notification-events.service';
import { NotificationRemindersService } from '../../src/notifications/notification-reminders.service';
import { NotificationsService } from '../../src/notifications/notifications.service';
import { PrismaService } from '../../src/prisma/prisma.service';

interface FakeSettings {
  userId: string;
  notificationsEnabled: boolean;
  utcOffsetMinutes?: number | null;
}

interface FakeActivity {
  userId: string;
  at: Date;
}

function createRemindersFakeStore() {
  const settings: FakeSettings[] = [];
  const notifications: Notification[] = [];
  const workouts: FakeActivity[] = [];
  const meals: FakeActivity[] = [];
  const metrics: FakeActivity[] = [];
  let currentNow = new Date('2026-11-28T15:00:00.000Z');

  const inRange = (value: Date, range?: { gte?: Date; lt?: Date }) => {
    if (!range) return true;
    if (range.gte && value < range.gte) return false;
    if (range.lt && value >= range.lt) return false;
    return true;
  };

  const prisma = {
    userSettings: {
      findMany: ({ where }: { where: { notificationsEnabled: boolean } }) =>
        Promise.resolve(
          settings
            .filter(
              (s) => s.notificationsEnabled === where.notificationsEnabled,
            )
            .map((s) => ({
              userId: s.userId,
              utcOffsetMinutes: s.utcOffsetMinutes ?? null,
            })),
        ),
      findUnique: ({ where }: { where: { userId: string } }) =>
        Promise.resolve(
          settings.find((s) => s.userId === where.userId) ?? null,
        ),
    },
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
        // Modela el índice único (userId, type, dedupeKey) de PostgreSQL.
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
          createdAt: new Date(currentNow),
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
          createdAt?: { gte?: Date; lt?: Date };
          dedupeKey?: { in: string[] };
        };
      }) =>
        Promise.resolve(
          notifications.filter(
            (n) =>
              n.userId === where.userId &&
              (!where.type || n.type === where.type) &&
              inRange(n.createdAt, where.createdAt) &&
              (!where.dedupeKey ||
                (n.dedupeKey !== null &&
                  where.dedupeKey.in.includes(n.dedupeKey))),
          ),
        ),
    },
    workoutSession: {
      count: ({
        where,
      }: {
        where: { userId: string; startedAt: { gte: Date; lt: Date } };
      }) =>
        Promise.resolve(
          workouts.filter(
            (w) => w.userId === where.userId && inRange(w.at, where.startedAt),
          ).length,
        ),
    },
    mealLog: {
      count: ({
        where,
      }: {
        where: { userId: string; eatenAt: { gte: Date; lt: Date } };
      }) =>
        Promise.resolve(
          meals.filter(
            (m) => m.userId === where.userId && inRange(m.at, where.eatenAt),
          ).length,
        ),
    },
    bodyMetric: {
      count: ({
        where,
      }: {
        where: { userId: string; measuredAt: { gte: Date; lt: Date } };
      }) =>
        Promise.resolve(
          metrics.filter(
            (b) => b.userId === where.userId && inRange(b.at, where.measuredAt),
          ).length,
        ),
    },
  };

  return {
    settings,
    notifications,
    workouts,
    meals,
    metrics,
    prisma,
    setNow(date: Date) {
      currentNow = date;
    },
  };
}

describe('NotificationRemindersService (NOTIF-BE-02.3)', () => {
  let service: NotificationRemindersService;
  let store: ReturnType<typeof createRemindersFakeStore>;

  beforeEach(async () => {
    store = createRemindersFakeStore();

    const moduleRef = await Test.createTestingModule({
      providers: [
        NotificationsService,
        NotificationEventsService,
        NotificationRemindersService,
        { provide: PrismaService, useValue: store.prisma },
      ],
    }).compile();

    service = moduleRef.get(NotificationRemindersService);
  });

  it('gate P3: no genera recordatorios si notificationsEnabled es false o no existe UserSettings', async () => {
    store.settings.push({
      userId: 'user-disabled',
      notificationsEnabled: false,
    });

    const day = new Date('2026-11-28T15:00:00.000Z');
    const disabledResult = await service.runDailyRemindersForUser(
      'user-disabled',
      day,
    );
    const missingResult = await service.runDailyRemindersForUser(
      'user-without-settings',
      day,
    );

    expect(disabledResult).toEqual([]);
    expect(missingResult).toEqual([]);
    expect(store.notifications).toHaveLength(0);
  });

  it('gate P3: genera recordatorios por categoría pendiente cuando notificationsEnabled es true', async () => {
    store.settings.push({ userId: 'user-enabled', notificationsEnabled: true });
    store.workouts.push({
      userId: 'user-enabled',
      at: new Date('2026-11-28T10:00:00.000Z'),
    });

    const day = new Date('2026-11-28T15:00:00.000Z');
    const triggered = await service.runDailyRemindersForUser(
      'user-enabled',
      day,
    );

    expect(triggered).toEqual(['meals', 'biometrics']);
    expect(store.notifications).toHaveLength(2);
    expect(
      store.notifications.every(
        (n) => n.type === NotificationType.REMINDER && n.isRead === false,
      ),
    ).toBe(true);
  });

  it('deduplicación diaria (sin desfase guardado = UTC): no duplica recordatorios en el mismo día y permite al día siguiente', async () => {
    store.settings.push({ userId: 'user-enabled', notificationsEnabled: true });

    const day1 = new Date('2026-11-28T12:00:00.000Z');
    store.setNow(day1);

    const firstRun = await service.runDailyReminders(day1);
    const secondRunSameDay = await service.runDailyReminders(
      new Date('2026-11-28T21:00:00.000Z'),
    );

    expect(firstRun).toEqual({
      referenceDate: '2026-11-28T12:00:00.000Z',
      evaluatedUsers: 1,
      createdCount: 3,
      createdByCategory: { workout: 1, meals: 1, biometrics: 1 },
    });
    expect(secondRunSameDay.createdCount).toBe(0);
    expect(store.notifications).toHaveLength(3);

    const day2 = new Date('2026-11-29T12:00:00.000Z');
    store.setNow(day2);
    const nextDayRun = await service.runDailyReminders(day2);

    expect(nextDayRun.referenceDate).toBe('2026-11-29T12:00:00.000Z');
    expect(nextDayRun.createdCount).toBe(3);
    expect(store.notifications).toHaveLength(6);
  });
  describe('AUD-10: día local del usuario (A-13)', () => {
    const categories = (userId: string) =>
      store.notifications
        .filter((n) => n.userId === userId)
        .map((n) => n.dedupeKey)
        .sort();

    it('UTC-6: un entrenamiento a las 19:00 del 10 (01:00Z del 11) no cuenta para el día local 11 y el recordatorio sí se envía', async () => {
      store.settings.push({
        userId: 'user-mx',
        notificationsEnabled: true,
        utcOffsetMinutes: -360,
      });
      store.workouts.push({
        userId: 'user-mx',
        at: new Date('2026-11-11T01:00:00.000Z'),
      });

      // 14:00 del 11 de noviembre en UTC-6.
      const triggered = await service.runDailyRemindersForUser(
        'user-mx',
        new Date('2026-11-11T20:00:00.000Z'),
      );

      expect(triggered).toEqual(['workout', 'meals', 'biometrics']);
      expect(categories('user-mx')).toEqual([
        'biometrics:2026-11-11',
        'meals:2026-11-11',
        'workout:2026-11-11',
      ]);
    });

    it('UTC-6: ese mismo entrenamiento sí cuenta para el día local 10 aunque en UTC ya sea 11', async () => {
      store.settings.push({
        userId: 'user-mx',
        notificationsEnabled: true,
        utcOffsetMinutes: -360,
      });
      store.workouts.push({
        userId: 'user-mx',
        at: new Date('2026-11-11T01:00:00.000Z'),
      });

      // 21:00 del 10 de noviembre en UTC-6 (03:00Z del 11).
      const triggered = await service.runDailyRemindersForUser(
        'user-mx',
        new Date('2026-11-11T03:00:00.000Z'),
      );

      expect(triggered).toEqual(['meals', 'biometrics']);
      expect(categories('user-mx')).toEqual([
        'biometrics:2026-11-10',
        'meals:2026-11-10',
      ]);
    });

    it('UTC+9: una comida a la 01:00 del 11 (16:00Z del 10) cuenta para el día local 11', async () => {
      store.settings.push({
        userId: 'user-jp',
        notificationsEnabled: true,
        utcOffsetMinutes: 540,
      });
      store.meals.push({
        userId: 'user-jp',
        at: new Date('2026-11-10T16:00:00.000Z'),
      });

      // 14:00 del 11 de noviembre en UTC+9.
      const triggered = await service.runDailyRemindersForUser(
        'user-jp',
        new Date('2026-11-11T05:00:00.000Z'),
      );

      expect(triggered).toEqual(['workout', 'biometrics']);
      expect(categories('user-jp')).toEqual([
        'biometrics:2026-11-11',
        'workout:2026-11-11',
      ]);
    });

    it('UTC+5:30: el lote usa el desfase de cada usuario y una segunda corrida el mismo día local no duplica', async () => {
      store.settings.push(
        {
          userId: 'user-mx',
          notificationsEnabled: true,
          utcOffsetMinutes: -360,
        },
        {
          userId: 'user-in',
          notificationsEnabled: true,
          utcOffsetMinutes: 330,
        },
      );
      store.metrics.push(
        // 23:30 del 10 en UTC-6: día local 10, no 11.
        { userId: 'user-mx', at: new Date('2026-11-11T05:30:00.000Z') },
        // 00:30 del 11 en UTC+5:30 (19:00Z del 10): día local 11.
        { userId: 'user-in', at: new Date('2026-11-10T19:00:00.000Z') },
      );

      const reference = new Date('2026-11-11T12:00:00.000Z');
      const first = await service.runDailyReminders(reference);
      const second = await service.runDailyReminders(
        new Date('2026-11-11T13:00:00.000Z'),
      );

      expect(first.evaluatedUsers).toBe(2);
      expect(first.createdByCategory).toEqual({
        workout: 2,
        meals: 2,
        biometrics: 1,
      });
      expect(second.createdCount).toBe(0);
      expect(categories('user-mx')).toEqual([
        'biometrics:2026-11-11',
        'meals:2026-11-11',
        'workout:2026-11-11',
      ]);
      expect(categories('user-in')).toEqual([
        'meals:2026-11-11',
        'workout:2026-11-11',
      ]);
    });

    it('dos ejecuciones simultáneas no duplican: la restricción única gana la carrera y el P2002 cuenta como ya enviado', async () => {
      store.settings.push({
        userId: 'user-mx',
        notificationsEnabled: true,
        utcOffsetMinutes: -360,
      });
      const reference = new Date('2026-11-11T20:00:00.000Z');

      const [a, b] = await Promise.all([
        service.runDailyReminders(reference),
        service.runDailyReminders(reference),
      ]);

      expect(a.createdCount + b.createdCount).toBe(3);
      expect(store.notifications).toHaveLength(3);
      expect(categories('user-mx')).toEqual([
        'biometrics:2026-11-11',
        'meals:2026-11-11',
        'workout:2026-11-11',
      ]);
    });
  });
});
