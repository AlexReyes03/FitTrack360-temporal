import { Injectable } from '@nestjs/common';
import { NotificationType, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  NotificationEventsService,
  type ReminderCategory,
} from './notification-events.service';

export const REMINDER_CATEGORIES: readonly ReminderCategory[] = [
  'workout',
  'meals',
  'biometrics',
] as const;

export interface DailyReminderRunSummary {
  utcDate: string;
  evaluatedUsers: number;
  createdCount: number;
  createdByCategory: Record<ReminderCategory, number>;
}

interface UtcDayWindow {
  start: Date;
  end: Date;
  dateKey: string;
}

function utcDayWindow(referenceDate: Date): UtcDayWindow {
  const start = new Date(
    Date.UTC(
      referenceDate.getUTCFullYear(),
      referenceDate.getUTCMonth(),
      referenceDate.getUTCDate(),
      0,
      0,
      0,
      0,
    ),
  );
  const end = new Date(start.getTime() + 24 * 60 * 60 * 1000);
  const dateKey = start.toISOString().slice(0, 10);
  return { start, end, dateKey };
}

function extractReminderCategory(
  metadata: Prisma.JsonValue | null | undefined,
  dateKey: string,
): ReminderCategory | null {
  if (!metadata || typeof metadata !== 'object' || Array.isArray(metadata)) {
    return null;
  }
  const record = metadata as Record<string, unknown>;
  const category = record['category'];
  if (
    category === 'workout' ||
    category === 'meals' ||
    category === 'biometrics'
  ) {
    return category;
  }
  const dedupeKey = record['dedupeKey'];
  if (typeof dedupeKey === 'string') {
    for (const candidate of REMINDER_CATEGORIES) {
      if (dedupeKey === `${candidate}:${dateKey}`) {
        return candidate;
      }
    }
  }
  return null;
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
 * - Deduplicación diaria UTC: máximo 1 recordatorio por categoría y usuario en el mismo día UTC.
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
    const { dateKey } = utcDayWindow(referenceDate);
    const optedInUsers = await this.prisma.userSettings.findMany({
      where: { notificationsEnabled: true },
      select: { userId: true },
    });

    const createdByCategory: Record<ReminderCategory, number> = {
      workout: 0,
      meals: 0,
      biometrics: 0,
    };
    let createdCount = 0;

    for (const { userId } of optedInUsers) {
      const triggered = await this.runDailyRemindersForUser(
        userId,
        referenceDate,
      );
      for (const category of triggered) {
        createdByCategory[category] += 1;
        createdCount += 1;
      }
    }

    return {
      utcDate: dateKey,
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
      select: { notificationsEnabled: true },
    });
    if (settings?.notificationsEnabled !== true) {
      return [];
    }

    const { start, end, dateKey } = utcDayWindow(referenceDate);
    const existingReminders = await this.prisma.notification.findMany({
      where: {
        userId,
        type: NotificationType.REMINDER,
        createdAt: { gte: start, lt: end },
      },
      select: { metadata: true },
    });

    const alreadySent = new Set<ReminderCategory>();
    for (const row of existingReminders) {
      const category = extractReminderCategory(row.metadata, dateKey);
      if (category) {
        alreadySent.add(category);
      }
    }

    const [workoutCount, mealCount, metricCount] = await Promise.all([
      alreadySent.has('workout')
        ? Promise.resolve(1)
        : this.prisma.workoutSession.count({
            where: { userId, startedAt: { gte: start, lt: end } },
          }),
      alreadySent.has('meals')
        ? Promise.resolve(1)
        : this.prisma.mealLog.count({
            where: { userId, eatenAt: { gte: start, lt: end } },
          }),
      alreadySent.has('biometrics')
        ? Promise.resolve(1)
        : this.prisma.bodyMetric.count({
            where: { userId, measuredAt: { gte: start, lt: end } },
          }),
    ]);

    const pending: ReminderCategory[] = [];
    if (!alreadySent.has('workout') && workoutCount === 0) {
      pending.push('workout');
    }
    if (!alreadySent.has('meals') && mealCount === 0) {
      pending.push('meals');
    }
    if (!alreadySent.has('biometrics') && metricCount === 0) {
      pending.push('biometrics');
    }

    const triggered: ReminderCategory[] = [];
    for (const category of pending) {
      const created = await this.notificationEvents.recordDailyReminder(
        userId,
        category,
        dateKey,
      );
      if (created) {
        triggered.push(category);
      }
    }

    return triggered;
  }
}
