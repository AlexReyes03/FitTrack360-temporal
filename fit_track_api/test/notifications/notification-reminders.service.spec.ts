import { Test } from '@nestjs/testing';
import { Notification, NotificationType, Prisma } from '@prisma/client';
import { NotificationEventsService } from '../../src/notifications/notification-events.service';
import { NotificationRemindersService } from '../../src/notifications/notification-reminders.service';
import { NotificationsService } from '../../src/notifications/notifications.service';
import { PrismaService } from '../../src/prisma/prisma.service';

interface FakeSettings {
  userId: string;
  notificationsEnabled: boolean;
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
            .map((s) => ({ userId: s.userId })),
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
        };
      }) => {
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
        };
      }) =>
        Promise.resolve(
          notifications.filter(
            (n) =>
              n.userId === where.userId &&
              (!where.type || n.type === where.type) &&
              inRange(n.createdAt, where.createdAt),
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

  it('deduplicación diaria UTC: no duplica recordatorios en el mismo día y permite al día siguiente', async () => {
    store.settings.push({ userId: 'user-enabled', notificationsEnabled: true });

    const day1 = new Date('2026-11-28T12:00:00.000Z');
    store.setNow(day1);

    const firstRun = await service.runDailyReminders(day1);
    const secondRunSameDay = await service.runDailyReminders(
      new Date('2026-11-28T21:00:00.000Z'),
    );

    expect(firstRun).toEqual({
      utcDate: '2026-11-28',
      evaluatedUsers: 1,
      createdCount: 3,
      createdByCategory: { workout: 1, meals: 1, biometrics: 1 },
    });
    expect(secondRunSameDay.createdCount).toBe(0);
    expect(store.notifications).toHaveLength(3);

    const day2 = new Date('2026-11-29T12:00:00.000Z');
    store.setNow(day2);
    const nextDayRun = await service.runDailyReminders(day2);

    expect(nextDayRun.utcDate).toBe('2026-11-29');
    expect(nextDayRun.createdCount).toBe(3);
    expect(store.notifications).toHaveLength(6);
  });
});
