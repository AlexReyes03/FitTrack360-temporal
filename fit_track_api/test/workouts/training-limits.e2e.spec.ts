import { INestApplication } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { App } from 'supertest/types';
import { configureApp } from '../../src/app.setup';
import {
  FIREBASE_TOKEN_VERIFIER,
  MockFirebaseTokenVerifier,
} from '../../src/auth/firebase-token.verifier';
import { PrismaModule } from '../../src/prisma/prisma.module';
import { PrismaService } from '../../src/prisma/prisma.service';
import { ProgressModule } from '../../src/progress/progress.module';
import { RoutinesModule } from '../../src/routines/routines.module';
import { WorkoutsModule } from '../../src/workouts/workouts.module';
import { createProgressStore } from '../progress/progress.fakes';

// AUD-08 (#268): valores fuera de rango responden 400 con el formato
// estándar, nunca 500. La validación corre antes de tocar la base, así que
// basta con un Prisma falso que solo conoce al usuario.

describe('Cotas de entrenamientos por HTTP (AUD-08)', () => {
  let app: INestApplication<App>;
  const token = 'mock:firebase-ana:ana@test.com';
  const sessionId = '3fa85f64-5717-4562-b3fc-2c963f66afa6';
  const set = { exerciseId: '0001', order: 1, weight: 80, reps: 10 };
  const workout = { startedAt: '2026-11-04T10:00:00.000Z' };
  const entry = { exerciseId: '0001', position: 1, targetSets: 3 };

  beforeAll(async () => {
    const store = createProgressStore({
      users: [
        { id: 'user-ana', firebaseUid: 'firebase-ana', email: 'ana@test.com' },
      ],
    });
    const moduleRef = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({
          isGlobal: true,
          ignoreEnvFile: true,
          load: [
            () => ({ FIREBASE_AUTH_MODE: 'mock', SMTP_HOST: 'localhost' }),
          ],
        }),
        PrismaModule,
        WorkoutsModule,
        RoutinesModule,
        ProgressModule,
      ],
    })
      .overrideProvider(PrismaService)
      .useValue(store)
      .overrideProvider(FIREBASE_TOKEN_VERIFIER)
      .useValue(new MockFirebaseTokenVerifier())
      .compile();

    app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app);
    await app.init();
  });

  afterAll(async () => {
    await app.close();
  });

  const send = (method: 'post' | 'patch', path: string, body: object) =>
    request(app.getHttpServer())
      [method](`/api/v1${path}`)
      .set('Authorization', `Bearer ${token}`)
      .send(body);

  const expectValidationError = (res: request.Response) => {
    expect(res.status).toBe(400);
    expect(res.body).toEqual({
      code: 'VALIDATION_ERROR',
      message: expect.any(String),
      requestId: expect.any(String),
    });
  };

  it.each([
    ['reps que desborda el entero de Postgres', { reps: 2_147_483_648 }],
    ['reps por encima de 1000', { reps: 1001 }],
    ['peso por encima de 1000 kg', { weight: 1000.5 }],
    ['peso enorme', { weight: 1e308 }],
    ['orden que desborda el entero', { order: 2_147_483_648 }],
  ])('POST /workouts con %s responde 400', async (_label, patch) => {
    expectValidationError(
      await send('post', '/workouts', {
        ...workout,
        sets: [{ ...set, ...patch }],
      }),
    );
  });

  it('POST /workouts con notas de más de 1000 caracteres responde 400', async () => {
    const res = await send('post', '/workouts', {
      ...workout,
      notes: 'n'.repeat(1001),
    });
    expectValidationError(res);
    expect(res.body.message).toContain('notes');
  });

  it('POST /workouts con más de 10 000 series responde 400', async () => {
    const sets = Array.from({ length: 10_001 }, (_, index) => ({
      ...set,
      order: index + 1,
    }));
    expectValidationError(
      await send('post', '/workouts', { ...workout, sets }),
    );
  });

  it('PATCH /workouts/:id con reps fuera de rango responde 400', async () => {
    expectValidationError(
      await send('patch', `/workouts/${sessionId}`, {
        sets: [{ ...set, reps: 2_147_483_648 }],
      }),
    );
  });

  it.each([
    ['posición que desborda el entero', { position: 2_147_483_648 }],
    ['repeticiones objetivo por encima de 1000', { targetReps: 1001 }],
  ])('POST /routines con %s responde 400', async (_label, patch) => {
    expectValidationError(
      await send('post', '/routines', {
        name: 'Fuerza',
        exercises: [{ ...entry, targetReps: 10, ...patch }],
      }),
    );
  });

  it('POST /progress con peso corporal por encima de 500 kg responde 400', async () => {
    expectValidationError(
      await send('post', '/progress', {
        measuredAt: '2026-11-10T07:30:00.000Z',
        weightKg: 1e308,
      }),
    );
  });
});
