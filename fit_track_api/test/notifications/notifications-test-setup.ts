import { randomUUID } from 'node:crypto';
import { INestApplication } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import {
  type DevicePlatform,
  type DeviceToken,
  type Notification,
  type NotificationType,
  type Prisma,
} from '@prisma/client';
import { App } from 'supertest/types';
import { APP_HTTP_OPTIONS, configureApp } from '../../src/app.setup';
import { AuthModule } from '../../src/auth/auth.module';
import {
  FIREBASE_TOKEN_VERIFIER,
  MOCK_ID_TOKEN_PREFIX,
  MockFirebaseTokenVerifier,
} from '../../src/auth/firebase-token.verifier';
import { NotificationEventsService } from '../../src/notifications/notification-events.service';
import { NotificationRemindersService } from '../../src/notifications/notification-reminders.service';
import { NotificationsModule } from '../../src/notifications/notifications.module';
import { MockPushMessagingClient } from '../../src/notifications/push/mock.messaging-client';
import { PUSH_MESSAGING_CLIENT } from '../../src/notifications/push/push-messaging.client';
import { PrismaModule } from '../../src/prisma/prisma.module';
import { PrismaService } from '../../src/prisma/prisma.service';

export interface NotificationTestActor {
  id: string;
  firebaseUid: string;
  email: string;
  username: string;
  displayName: string;
  accessToken: string;
  bearer: string;
}

interface StoredActivity {
  userId: string;
  at: Date;
}

interface DateRangeFilter {
  gte?: Date;
  lt?: Date;
}

interface NotificationWhereFilter {
  id?: string;
  userId?: string;
  isRead?: boolean;
  type?: NotificationType;
  createdAt?: DateRangeFilter;
}

function matchesDateRange(value: Date, range?: DateRangeFilter): boolean {
  if (!range) return true;
  if (range.gte && value < range.gte) return false;
  if (range.lt && value >= range.lt) return false;
  return true;
}

function matchesNotificationWhere(
  row: Notification,
  where?: NotificationWhereFilter,
): boolean {
  if (!where) return true;
  if (where.id !== undefined && row.id !== where.id) return false;
  if (where.userId !== undefined && row.userId !== where.userId) return false;
  if (where.isRead !== undefined && row.isRead !== where.isRead) return false;
  if (where.type !== undefined && row.type !== where.type) return false;
  if (!matchesDateRange(row.createdAt, where.createdAt)) return false;
  return true;
}

/**
 * Almacén Prisma en memoria para pruebas e2e offline de notificaciones (NOTIF-BE-05).
 * Modela usuarios A y B, Notification, DeviceToken, UserSettings y actividad diaria
 * para ejercitar BE-01..BE-04 y la matriz S4 sin red ni PostgreSQL externo.
 */
export function createNotificationsIntegrationStore() {
  const users = [
    {
      id: '11111111-1111-4111-8111-111111111111',
      firebaseUid: 'firebase-notif-user-a',
      email: 'user-a.notif@fittrack360.local',
      username: 'notif_user_a',
      displayName: 'Usuario A Notificaciones',
      passwordHash: null as string | null,
      privacyConsentAt: new Date('2026-11-01T00:00:00.000Z'),
      privacyNoticeVersion: '2',
      createdAt: new Date('2026-11-01T00:00:00.000Z'),
      updatedAt: new Date('2026-11-01T00:00:00.000Z'),
    },
    {
      id: '22222222-2222-4222-8222-222222222222',
      firebaseUid: 'firebase-notif-user-b',
      email: 'user-b.notif@fittrack360.local',
      username: 'notif_user_b',
      displayName: 'Usuario B Notificaciones',
      passwordHash: null as string | null,
      privacyConsentAt: new Date('2026-11-01T00:00:00.000Z'),
      privacyNoticeVersion: '2',
      createdAt: new Date('2026-11-01T00:00:00.000Z'),
      updatedAt: new Date('2026-11-01T00:00:00.000Z'),
    },
  ];

  const notifications: Notification[] = [];
  const deviceTokens: DeviceToken[] = [];
  const settings = new Map<string, { notificationsEnabled: boolean }>();
  const workouts: StoredActivity[] = [];
  const meals: StoredActivity[] = [];
  const metrics: StoredActivity[] = [];
  let fixedClock: Date | null = null;
  let seqMs = 0;

  const nextTimestamp = (): Date => {
    seqMs += 1000;
    if (fixedClock) {
      return new Date(fixedClock.getTime() + seqMs);
    }
    return new Date(Date.now() + seqMs);
  };

  const store = {
    users,
    notifications,
    deviceTokens,
    settings,
    workouts,
    meals,
    metrics,
    setClock(date: Date | null): void {
      fixedClock = date ? new Date(date.getTime()) : null;
      seqMs = 0;
    },
    reset(): void {
      notifications.length = 0;
      deviceTokens.length = 0;
      settings.clear();
      workouts.length = 0;
      meals.length = 0;
      metrics.length = 0;
      fixedClock = null;
      seqMs = 0;
    },
    $transaction: async <T>(fn: (tx: unknown) => Promise<T>): Promise<T> => {
      const deviceSnapshot = deviceTokens.map((row) => ({ ...row }));
      const notifSnapshot = notifications.map((row) => ({ ...row }));
      try {
        return await fn(store);
      } catch (error) {
        deviceTokens.splice(0, deviceTokens.length, ...deviceSnapshot);
        notifications.splice(0, notifications.length, ...notifSnapshot);
        throw error;
      }
    },
    user: {
      findUnique: ({
        where,
      }: {
        where: {
          id?: string;
          firebaseUid?: string;
          email?: string;
          username?: string;
        };
      }) => {
        const found =
          users.find(
            (u) =>
              (where.id !== undefined && u.id === where.id) ||
              (where.firebaseUid !== undefined &&
                u.firebaseUid === where.firebaseUid) ||
              (where.email !== undefined && u.email === where.email) ||
              (where.username !== undefined && u.username === where.username),
          ) ?? null;
        return Promise.resolve(found ? { ...found } : null);
      },
    },
    userSettings: {
      findUnique: ({ where }: { where: { userId: string } }) => {
        const row = settings.get(where.userId);
        return Promise.resolve(row ? { userId: where.userId, ...row } : null);
      },
      findMany: ({
        where,
      }: {
        where?: { notificationsEnabled?: boolean };
      } = {}) => {
        const rows: Array<{ userId: string; notificationsEnabled: boolean }> =
          [];
        for (const [userId, value] of settings.entries()) {
          if (
            where?.notificationsEnabled === undefined ||
            value.notificationsEnabled === where.notificationsEnabled
          ) {
            rows.push({
              userId,
              notificationsEnabled: value.notificationsEnabled,
            });
          }
        }
        return Promise.resolve(rows);
      },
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
      }): Promise<Notification> => {
        const row: Notification = {
          id: randomUUID(),
          userId: data.userId,
          type: data.type,
          title: data.title,
          body: data.body,
          isRead: data.isRead,
          readAt: null,
          targetRoute: data.targetRoute,
          metadata: (data.metadata ?? null) as Prisma.JsonValue,
          dedupeKey: data.dedupeKey ?? null,
          createdAt: nextTimestamp(),
        };
        notifications.push(row);
        return Promise.resolve({ ...row });
      },
      findMany: ({
        where,
        skip,
        take,
      }: {
        where?: NotificationWhereFilter;
        skip?: number;
        take?: number;
      } = {}): Promise<Notification[]> => {
        const sorted = notifications
          .filter((n) => matchesNotificationWhere(n, where))
          .sort(
            (a, b) =>
              b.createdAt.getTime() - a.createdAt.getTime() ||
              b.id.localeCompare(a.id),
          );
        const offset = skip ?? 0;
        const sliced =
          take !== undefined
            ? sorted.slice(offset, offset + take)
            : sorted.slice(offset);
        return Promise.resolve(sliced.map((row) => ({ ...row })));
      },
      count: ({ where }: { where?: NotificationWhereFilter } = {}) =>
        Promise.resolve(
          notifications.filter((n) => matchesNotificationWhere(n, where))
            .length,
        ),
      findFirst: ({ where }: { where?: NotificationWhereFilter }) => {
        const found =
          notifications.find((n) => matchesNotificationWhere(n, where)) ?? null;
        return Promise.resolve(found ? { ...found } : null);
      },
      updateMany: ({
        where,
        data,
      }: {
        where?: NotificationWhereFilter;
        data: { isRead: boolean; readAt: Date | null };
      }) => {
        const matched = notifications.filter((n) =>
          matchesNotificationWhere(n, where),
        );
        for (const row of matched) {
          row.isRead = data.isRead;
          row.readAt = data.readAt;
        }
        return Promise.resolve({ count: matched.length });
      },
      deleteMany: ({ where }: { where?: NotificationWhereFilter }) => {
        let count = 0;
        for (let i = notifications.length - 1; i >= 0; i -= 1) {
          if (matchesNotificationWhere(notifications[i], where)) {
            notifications.splice(i, 1);
            count += 1;
          }
        }
        return Promise.resolve({ count });
      },
    },
    deviceToken: {
      findUnique: ({
        where,
        select,
      }: {
        where: { id?: string; token?: string };
        select?: Partial<Record<keyof DeviceToken, boolean>>;
      }) => {
        const match = deviceTokens.find(
          (row) =>
            (where.id !== undefined && row.id === where.id) ||
            (where.token !== undefined && row.token === where.token),
        );
        if (!match) return Promise.resolve(null);
        if (!select) return Promise.resolve({ ...match });
        const projected: Partial<DeviceToken> = {};
        for (const [key, enabled] of Object.entries(select)) {
          if (enabled) {
            const k = key as keyof DeviceToken;
            (projected as Record<string, unknown>)[k] = match[k];
          }
        }
        return Promise.resolve(projected);
      },
      findFirst: ({
        where,
      }: {
        where: {
          id?: string;
          userId?: string;
          deviceLabel?: string;
          lastSeenAt?: DateRangeFilter;
        };
      }) => {
        const match = deviceTokens.find(
          (row) =>
            (where.id === undefined || row.id === where.id) &&
            (where.userId === undefined || row.userId === where.userId) &&
            (where.deviceLabel === undefined ||
              row.deviceLabel === where.deviceLabel) &&
            matchesDateRange(row.lastSeenAt, where.lastSeenAt),
        );
        return Promise.resolve(match ? { ...match } : null);
      },
      findMany: ({
        where,
        orderBy,
        select,
      }: {
        where?: { userId?: string };
        orderBy?: { lastSeenAt?: 'asc' | 'desc' };
        select?: Partial<Record<keyof DeviceToken, boolean>>;
      } = {}) => {
        const filtered = deviceTokens
          .filter(
            (row) => where?.userId === undefined || row.userId === where.userId,
          )
          .map((row) => ({ ...row }));
        if (orderBy?.lastSeenAt === 'desc') {
          filtered.sort(
            (a, b) => b.lastSeenAt.getTime() - a.lastSeenAt.getTime(),
          );
        } else if (orderBy?.lastSeenAt === 'asc') {
          filtered.sort(
            (a, b) => a.lastSeenAt.getTime() - b.lastSeenAt.getTime(),
          );
        }
        if (!select) {
          return Promise.resolve(filtered);
        }
        return Promise.resolve(
          filtered.map((row) => {
            const projected: Partial<DeviceToken> = {};
            for (const [key, enabled] of Object.entries(select)) {
              if (enabled) {
                const k = key as keyof DeviceToken;
                (projected as Record<string, unknown>)[k] = row[k];
              }
            }
            return projected;
          }),
        );
      },
      upsert: ({
        where,
        create,
        update,
      }: {
        where: { token: string };
        create: {
          userId: string;
          token: string;
          platform: DevicePlatform;
          deviceLabel?: string | null;
          lastSeenAt?: Date;
        };
        update: {
          userId?: string;
          platform?: DevicePlatform;
          deviceLabel?: string | null;
          lastSeenAt?: Date;
        };
      }) => {
        const now = new Date();
        const existing = deviceTokens.find((row) => row.token === where.token);
        if (existing) {
          if (update.userId !== undefined) existing.userId = update.userId;
          if (update.platform !== undefined)
            existing.platform = update.platform;
          if (update.deviceLabel !== undefined) {
            existing.deviceLabel = update.deviceLabel;
          }
          if (update.lastSeenAt !== undefined) {
            existing.lastSeenAt = update.lastSeenAt;
          }
          existing.updatedAt = now;
          return Promise.resolve({ ...existing });
        }

        const created: DeviceToken = {
          id: randomUUID(),
          userId: create.userId,
          token: create.token,
          platform: create.platform,
          deviceLabel: create.deviceLabel ?? null,
          lastSeenAt: create.lastSeenAt ?? now,
          createdAt: now,
          updatedAt: now,
        };
        deviceTokens.push(created);
        return Promise.resolve({ ...created });
      },
      deleteMany: ({
        where,
      }: {
        where: { id?: string; token?: string; userId?: string };
      }) => {
        let count = 0;
        for (let i = deviceTokens.length - 1; i >= 0; i -= 1) {
          const row = deviceTokens[i];
          const matchesId = where.id === undefined || row.id === where.id;
          const matchesToken =
            where.token === undefined || row.token === where.token;
          const matchesUser =
            where.userId === undefined || row.userId === where.userId;
          if (matchesId && matchesToken && matchesUser) {
            deviceTokens.splice(i, 1);
            count += 1;
          }
        }
        return Promise.resolve({ count });
      },
    },
    workoutSession: {
      count: ({
        where,
      }: {
        where: { userId: string; startedAt?: DateRangeFilter };
      }) =>
        Promise.resolve(
          workouts.filter(
            (row) =>
              row.userId === where.userId &&
              matchesDateRange(row.at, where.startedAt),
          ).length,
        ),
    },
    mealLog: {
      count: ({
        where,
      }: {
        where: { userId: string; eatenAt?: DateRangeFilter };
      }) =>
        Promise.resolve(
          meals.filter(
            (row) =>
              row.userId === where.userId &&
              matchesDateRange(row.at, where.eatenAt),
          ).length,
        ),
    },
    bodyMetric: {
      count: ({
        where,
      }: {
        where: { userId: string; measuredAt?: DateRangeFilter };
      }) =>
        Promise.resolve(
          metrics.filter(
            (row) =>
              row.userId === where.userId &&
              matchesDateRange(row.at, where.measuredAt),
          ).length,
        ),
    },
  };

  return store;
}

export interface NotificationsTestingContext {
  app: INestApplication<App>;
  store: ReturnType<typeof createNotificationsIntegrationStore>;
  pushMock: MockPushMessagingClient;
  events: NotificationEventsService;
  reminders: NotificationRemindersService;
  userA: NotificationTestActor;
  userB: NotificationTestActor;
  reset: () => void;
  flushPushDispatch: () => Promise<void>;
}

/**
 * Construye una aplicación NestJS offline para e2e de notificaciones con
 * `FIREBASE_AUTH_MODE=mock`, `FIREBASE_TOKEN_VERIFIER` mockeado para User A y User B
 * y `PUSH_MESSAGING_CLIENT` respaldado por `MockPushMessagingClient` (cero red FCM).
 */
export async function createNotificationsTestingContext(): Promise<NotificationsTestingContext> {
  const store = createNotificationsIntegrationStore();
  const pushMock = new MockPushMessagingClient();

  const moduleRef = await Test.createTestingModule({
    imports: [
      ConfigModule.forRoot({
        isGlobal: true,
        ignoreEnvFile: true,
        load: [
          () => ({
            FIREBASE_AUTH_MODE: 'mock',
            FIREBASE_MESSAGING_MODE: 'mock',
            SMTP_HOST: 'localhost',
          }),
        ],
      }),
      PrismaModule,
      AuthModule,
      NotificationsModule,
    ],
  })
    .overrideProvider(PrismaService)
    .useValue(store)
    .overrideProvider(FIREBASE_TOKEN_VERIFIER)
    .useValue(new MockFirebaseTokenVerifier())
    .overrideProvider(PUSH_MESSAGING_CLIENT)
    .useValue(pushMock)
    .compile();

  const app =
    moduleRef.createNestApplication<INestApplication<App>>(APP_HTTP_OPTIONS);
  configureApp(app);
  await app.init();

  const [rawA, rawB] = store.users;
  const toActor = (
    raw: (typeof store.users)[number],
  ): NotificationTestActor => {
    const accessToken = `${MOCK_ID_TOKEN_PREFIX}${raw.firebaseUid}:${raw.email}`;
    return {
      id: raw.id,
      firebaseUid: raw.firebaseUid,
      email: raw.email,
      username: raw.username,
      displayName: raw.displayName,
      accessToken,
      bearer: `Bearer ${accessToken}`,
    };
  };

  return {
    app,
    store,
    pushMock,
    events: moduleRef.get(NotificationEventsService),
    reminders: moduleRef.get(NotificationRemindersService),
    userA: toActor(rawA),
    userB: toActor(rawB),
    reset: () => {
      store.reset();
      pushMock.reset();
    },
    flushPushDispatch: async () => {
      for (let i = 0; i < 4; i += 1) {
        await new Promise((resolve) => setImmediate(resolve));
      }
    },
  };
}
