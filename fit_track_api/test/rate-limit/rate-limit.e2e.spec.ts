import { jest } from '@jest/globals';
import { INestApplication } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { App } from 'supertest/types';
import { APP_HTTP_OPTIONS, configureApp } from '../../src/app.setup';
import {
  MOCK_ID_TOKEN_PREFIX,
  FIREBASE_TOKEN_VERIFIER,
  MockFirebaseTokenVerifier,
} from '../../src/auth/firebase-token.verifier';
import { RATE_LIMIT_APP_GUARD } from '../../src/common/rate-limit/rate-limit.module';
import {
  UsdaHttpClient,
  type UsdaHttpResponse,
} from '../../src/foods/usda-http.client';
import { PrismaService } from '../../src/prisma/prisma.service';
import { StorageService } from '../../src/storage/storage.service';

jest.unstable_mockModule('firebase-admin/auth', () => ({ getAuth: jest.fn() }));

/** Límites bajos solo para esta suite; se restauran al terminar. */
const TEST_LIMITS: Record<string, string> = {
  RATE_LIMIT_AUTH: '4',
  RATE_LIMIT_AUTH_REGISTER: '3',
  RATE_LIMIT_FOODS_PER_USER: '3',
  RATE_LIMIT_UPLOADS_PER_USER: '2',
};

const USERS = [
  {
    id: '00000000-0000-4000-8000-00000000000a',
    firebaseUid: 'uid-a',
    email: 'a@fittrack.test',
    username: 'usuario_a',
  },
  {
    id: '00000000-0000-4000-8000-00000000000b',
    firebaseUid: 'uid-b',
    email: 'b@fittrack.test',
    username: 'usuario_b',
  },
];

function tokenFor(index: number): string {
  const user = USERS[index]!;
  return `${MOCK_ID_TOKEN_PREFIX}${user.firebaseUid}:${user.email}`;
}

type UserWhere = { firebaseUid?: string; email?: string; username?: string };

const fakePrisma = {
  user: {
    findUnique: ({ where }: { where: UserWhere }) =>
      Promise.resolve(
        USERS.find(
          (user) =>
            (where.firebaseUid !== undefined &&
              user.firebaseUid === where.firebaseUid) ||
            (where.email !== undefined && user.email === where.email) ||
            (where.username !== undefined && user.username === where.username),
        ) ?? null,
      ),
  },
};

class CountingUsdaHttpClient extends UsdaHttpClient {
  calls = 0;

  get(): Promise<UsdaHttpResponse> {
    this.calls += 1;
    return Promise.resolve({
      ok: true,
      status: 200,
      json: () => Promise.resolve({ foods: [] }),
    });
  }
}

const fakeStorage = {
  save: (_userId: string, file: Express.Multer.File) =>
    Promise.resolve({
      id: 'file-id',
      originalName: file.originalname,
      mimeType: file.mimetype,
      size: file.size,
    }),
};

describe('Rate limiting (AUD-03)', () => {
  const usda = new CountingUsdaHttpClient();
  const previousEnv: Record<string, string | undefined> = {};
  let app: INestApplication<App>;

  beforeAll(async () => {
    for (const [key, value] of Object.entries(TEST_LIMITS)) {
      previousEnv[key] = process.env[key];
      process.env[key] = value;
    }
    jest.spyOn(global, 'fetch').mockImplementation(() => {
      throw new Error('las pruebas no deben llamar a USDA');
    });

    // Import dinámico tras el mock de firebase-admin (mismo patrón que
    // foods.e2e); secuencial porque en paralelo compiten al enlazar ESM.
    const authPath: string = '../../src/auth/auth.module';
    const foodsPath: string = '../../src/foods/foods.module';
    const storagePath: string = '../../src/storage/storage.module';
    const { AuthModule } = (await import(
      authPath
    )) as typeof import('../../src/auth/auth.module');
    const { FoodsModule } = (await import(
      foodsPath
    )) as typeof import('../../src/foods/foods.module');
    const { StorageModule } = (await import(
      storagePath
    )) as typeof import('../../src/storage/storage.module');

    const moduleRef = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({
          isGlobal: true,
          ignoreEnvFile: true,
          load: [
            () => ({
              FIREBASE_AUTH_MODE: 'mock',
              FIREBASE_MESSAGING_MODE: 'disabled',
              USDA_FDC_API_KEY: 'test-usda-key',
              SMTP_HOST: 'localhost',
            }),
          ],
        }),
        AuthModule,
        FoodsModule,
        StorageModule,
      ],
      providers: [RATE_LIMIT_APP_GUARD],
    })
      .overrideProvider(PrismaService)
      .useValue(fakePrisma)
      .overrideProvider(FIREBASE_TOKEN_VERIFIER)
      .useValue(new MockFirebaseTokenVerifier())
      .overrideProvider(UsdaHttpClient)
      .useValue(usda)
      .overrideProvider(StorageService)
      .useValue(fakeStorage)
      .compile();

    app =
      moduleRef.createNestApplication<INestApplication<App>>(APP_HTTP_OPTIONS);
    configureApp(app);
    await app.init();
  });

  afterAll(async () => {
    jest.restoreAllMocks();
    await app.close();
    for (const [key, value] of Object.entries(previousEnv)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  });

  describe('POST /api/v1/auth/register', () => {
    const register = () =>
      request(app.getHttpServer())
        .post('/api/v1/auth/register')
        .set('Authorization', `Bearer ${tokenFor(0)}`)
        .send({
          username: 'usuario_a',
          displayName: 'Usuario A',
          privacyConsent: true,
          privacyNoticeVersion: '2',
        });

    it('responde 429 con el formato de error estándar al superar el límite', async () => {
      for (let attempt = 0; attempt < 3; attempt += 1) {
        const allowed = await register();
        expect(allowed.status).toBe(409);
        expect(allowed.headers['x-ratelimit-limit']).toBe('3');
      }

      const blocked = await register().expect(429);

      expect(blocked.body).toEqual({
        code: 'TOO_MANY_REQUESTS',
        message: 'Demasiadas solicitudes, espera un momento',
        requestId: expect.any(String),
      });
      expect(blocked.body.requestId).toBe(blocked.headers['x-request-id']);
      expect(Number(blocked.headers['retry-after'])).toBeGreaterThan(0);
    });
  });

  describe('POST /api/v1/auth/session', () => {
    it('aplica el límite de autenticación por IP', async () => {
      const session = () =>
        request(app.getHttpServer())
          .post('/api/v1/auth/session')
          .set('Authorization', `Bearer ${tokenFor(1)}`);

      for (let attempt = 0; attempt < 4; attempt += 1) {
        await session().expect(200);
      }
      const blocked = await session().expect(429);
      expect(blocked.body.code).toBe('TOO_MANY_REQUESTS');
    });
  });

  describe('GET /api/v1/foods/search', () => {
    it('limita por usuario: A agotado no bloquea a B desde la misma IP', async () => {
      const search = (index: number) =>
        request(app.getHttpServer())
          .get('/api/v1/foods/search')
          .query({ q: 'oats' })
          .set('Authorization', `Bearer ${tokenFor(index)}`);

      for (let attempt = 0; attempt < 3; attempt += 1) {
        const allowed = await search(0).expect(200);
        expect(allowed.headers['x-ratelimit-limit-user']).toBe('3');
      }
      const blocked = await search(0).expect(429);
      expect(blocked.body).toEqual({
        code: 'TOO_MANY_REQUESTS',
        message: 'Demasiadas solicitudes, espera un momento',
        requestId: expect.any(String),
      });

      const other = await search(1).expect(200);
      expect(other.headers['x-ratelimit-remaining-user']).toBe('2');

      // El 429 de A no llegó a USDA: solo 3 llamadas de A y 1 de B.
      expect(usda.calls).toBe(4);
    });

    it('sin sesión responde 401 y no consume el cupo del usuario', async () => {
      await request(app.getHttpServer())
        .get('/api/v1/foods/search')
        .query({ q: 'oats' })
        .expect(401);
    });
  });

  describe('POST /api/v1/storage/files', () => {
    it('limita las subidas por usuario', async () => {
      const upload = (index: number) =>
        request(app.getHttpServer())
          .post('/api/v1/storage/files')
          .set('Authorization', `Bearer ${tokenFor(index)}`)
          .attach('file', Buffer.from('hola'), {
            filename: 'nota.txt',
            contentType: 'text/plain',
          });

      await upload(0).expect(201);
      await upload(0).expect(201);
      const blocked = await upload(0).expect(429);
      expect(blocked.body.code).toBe('TOO_MANY_REQUESTS');

      await upload(1).expect(201);
    });
  });
});
