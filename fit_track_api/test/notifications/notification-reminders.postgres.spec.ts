import { randomUUID } from 'node:crypto';
import { NotificationType } from '@prisma/client';
import { NotificationEventsService } from '../../src/notifications/notification-events.service';
import { NotificationRemindersService } from '../../src/notifications/notification-reminders.service';
import { NotificationsService } from '../../src/notifications/notifications.service';
import { PrismaService } from '../../src/prisma/prisma.service';

/**
 * AUD-10 contra PostgreSQL real: dos procesos que corren el job a la vez no
 * duplican recordatorios gracias al índice único (userId, type, dedupeKey).
 *
 * Requiere una base con las migraciones aplicadas y se activa con
 * `TEST_DATABASE_URL` (por ejemplo, un contenedor temporal):
 *   TEST_DATABASE_URL=postgresql://ft:ft@127.0.0.1:5451/ft pnpm test -- notification-reminders.postgres
 * Sin la variable la suite se omite, como en CI.
 */
const databaseUrl = process.env.TEST_DATABASE_URL;
const describeWithDb = databaseUrl ? describe : describe.skip;

function remindersService(prisma: PrismaService): NotificationRemindersService {
  const events = new NotificationEventsService(
    new NotificationsService(prisma),
    prisma,
  );
  return new NotificationRemindersService(prisma, events);
}

describeWithDb('Recordatorios en PostgreSQL (AUD-10, A-13)', () => {
  // Dos clientes con su propio pool: simulan dos instancias del job.
  let first: PrismaService;
  let second: PrismaService;
  let userId: string;

  beforeAll(async () => {
    first = new PrismaService({ datasources: { db: { url: databaseUrl } } });
    second = new PrismaService({ datasources: { db: { url: databaseUrl } } });
    await Promise.all([first.$connect(), second.$connect()]);
  });

  afterAll(async () => {
    await Promise.all([first.$disconnect(), second.$disconnect()]);
  });

  beforeEach(async () => {
    userId = randomUUID();
    await first.user.create({
      data: {
        id: userId,
        firebaseUid: `aud10-${userId}`,
        email: `aud10-${userId}@test.local`,
        username: `aud10-${userId.slice(0, 8)}`,
        displayName: 'AUD-10',
        privacyConsentAt: new Date(),
        privacyNoticeVersion: 'test',
        settings: {
          create: { notificationsEnabled: true, utcOffsetMinutes: -360 },
        },
      },
    });
  });

  afterEach(async () => {
    await first.user.delete({ where: { id: userId } });
  });

  const reminders = () =>
    first.notification.findMany({
      where: { userId, type: NotificationType.REMINDER },
      select: { dedupeKey: true },
      orderBy: { dedupeKey: 'asc' },
    });

  it('dos ejecuciones simultáneas para un usuario crean un solo recordatorio por categoría', async () => {
    const reference = new Date('2026-11-11T20:00:00.000Z');
    const a = remindersService(first);
    const b = remindersService(second);

    const [left, right] = await Promise.all([
      a.runDailyRemindersForUser(userId, reference),
      b.runDailyRemindersForUser(userId, reference),
    ]);

    expect(left.length + right.length).toBe(3);
    await expect(reminders()).resolves.toEqual([
      { dedupeKey: 'biometrics:2026-11-11' },
      { dedupeKey: 'meals:2026-11-11' },
      { dedupeKey: 'workout:2026-11-11' },
    ]);
  });

  it('cinco corridas en paralelo del lote no duplican y respetan el día local UTC-6', async () => {
    // 19:00 del 10 en UTC-6 = 01:00Z del 11: no cuenta para el día local 11.
    await first.workoutSession.create({
      data: { userId, startedAt: new Date('2026-11-11T01:00:00.000Z') },
    });
    const reference = new Date('2026-11-11T20:00:00.000Z');
    const services = [first, second, first, second, first].map((prisma) =>
      remindersService(prisma),
    );

    await Promise.all(
      services.map((service) =>
        service.runDailyRemindersForUser(userId, reference),
      ),
    );

    await expect(reminders()).resolves.toEqual([
      { dedupeKey: 'biometrics:2026-11-11' },
      { dedupeKey: 'meals:2026-11-11' },
      { dedupeKey: 'workout:2026-11-11' },
    ]);
  });

  it('el mismo día local en otra corrida no crea nada y el día siguiente sí', async () => {
    const service = remindersService(first);

    await service.runDailyRemindersForUser(
      userId,
      new Date('2026-11-11T20:00:00.000Z'),
    );
    // 23:30 del 11 en UTC-6 (05:30Z del 12): sigue siendo el día local 11.
    const sameLocalDay = await service.runDailyRemindersForUser(
      userId,
      new Date('2026-11-12T05:30:00.000Z'),
    );
    const nextDay = await service.runDailyRemindersForUser(
      userId,
      new Date('2026-11-12T20:00:00.000Z'),
    );

    expect(sameLocalDay).toEqual([]);
    expect(nextDay).toEqual(['workout', 'meals', 'biometrics']);
    await expect(reminders()).resolves.toHaveLength(6);
  });
});
