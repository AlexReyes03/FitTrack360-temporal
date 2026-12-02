import { INestApplication } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { App } from 'supertest/types';
import { APP_HTTP_OPTIONS, configureApp } from '../../src/app.setup';
import { AuthModule } from '../../src/auth/auth.module';
import { EMAIL_NOT_VERIFIED_CODE } from '../../src/auth/auth.service';
import {
  FIREBASE_TOKEN_VERIFIER,
  MockFirebaseTokenVerifier,
} from '../../src/auth/firebase-token.verifier';
import { NotificationEventsService } from '../../src/notifications/notification-events.service';
import { PrismaModule } from '../../src/prisma/prisma.module';
import { PrismaService } from '../../src/prisma/prisma.service';

interface StoredUser {
  id: string;
  firebaseUid: string;
  email: string;
  username: string;
  displayName: string;
}

/** Prisma en memoria con lo que usan /auth/register y /auth/session. */
function createUserStore() {
  const users: StoredUser[] = [];
  return {
    users,
    user: {
      findUnique: ({ where }: { where: Partial<StoredUser> }) =>
        Promise.resolve(
          users.find(
            (u) =>
              (where.firebaseUid !== undefined &&
                u.firebaseUid === where.firebaseUid) ||
              (where.email !== undefined && u.email === where.email) ||
              (where.username !== undefined && u.username === where.username),
          ) ?? null,
        ),
      create: ({ data }: { data: Omit<StoredUser, 'id'> }) => {
        const row = { id: `user-${users.length + 1}`, ...data };
        users.push(row);
        return Promise.resolve(row);
      },
    },
  };
}

const registration = {
  username: 'ana',
  displayName: 'Ana',
  privacyConsent: true,
  privacyNoticeVersion: '2',
};

describe('AUD-02 · /api/v1/auth exige correo verificado (e2e)', () => {
  let app: INestApplication<App>;
  let store: ReturnType<typeof createUserStore>;

  beforeAll(async () => {
    store = createUserStore();
    const moduleRef = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({
          isGlobal: true,
          ignoreEnvFile: true,
          load: [
            () => ({
              FIREBASE_AUTH_MODE: 'mock',
              FIREBASE_MESSAGING_MODE: 'mock',
            }),
          ],
        }),
        PrismaModule,
        AuthModule,
      ],
    })
      .overrideProvider(PrismaService)
      .useValue(store)
      .overrideProvider(FIREBASE_TOKEN_VERIFIER)
      .useValue(new MockFirebaseTokenVerifier())
      .overrideProvider(NotificationEventsService)
      .useValue({
        recordNewLoginIfNeeded: () => Promise.resolve(null),
        recordPasswordChanged: () => Promise.resolve(null),
      })
      .compile();

    app =
      moduleRef.createNestApplication<INestApplication<App>>(APP_HTTP_OPTIONS);
    configureApp(app);
    await app.init();
  });

  beforeEach(() => {
    store.users.length = 0;
  });

  afterAll(async () => {
    await app.close();
  });

  const server = () => app.getHttpServer();

  it('register con email_verified=false responde 401 EMAIL_NOT_VERIFIED y no crea User', async () => {
    const res = await request(server())
      .post('/api/v1/auth/register')
      .set('Authorization', 'Bearer mock:uid-atacante:ana@test.com:unverified')
      .send(registration)
      .expect(401);

    expect(res.body).toMatchObject({
      code: EMAIL_NOT_VERIFIED_CODE,
      message: 'Verifica tu correo electrónico para continuar.',
    });
    expect(typeof res.body.requestId).toBe('string');
    expect(store.users).toHaveLength(0);
  });

  it('session con email_verified=false responde 401 EMAIL_NOT_VERIFIED', async () => {
    const res = await request(server())
      .post('/api/v1/auth/session')
      .set('Authorization', 'Bearer mock:uid-ana:ana@test.com:unverified')
      .expect(401);

    expect(res.body.code).toBe(EMAIL_NOT_VERIFIED_CODE);
  });

  it('con el correo verificado register y session siguen el flujo normal', async () => {
    const bearer = 'Bearer mock:uid-ana:ana@test.com';
    await request(server())
      .post('/api/v1/auth/register')
      .set('Authorization', bearer)
      .send(registration)
      .expect(201);

    const res = await request(server())
      .post('/api/v1/auth/session')
      .set('Authorization', bearer)
      .expect(200);
    expect(res.body).toMatchObject({
      email: 'ana@test.com',
      username: 'ana',
      firebaseUid: 'uid-ana',
    });
  });

  it('otros 401 conservan el código genérico UNAUTHORIZED', async () => {
    const res = await request(server())
      .post('/api/v1/auth/session')
      .set('Authorization', 'Bearer token-basura')
      .expect(401);
    expect(res.body.code).toBe('UNAUTHORIZED');
  });

  it('logout no exige correo verificado', async () => {
    await request(server())
      .post('/api/v1/auth/logout')
      .set('Authorization', 'Bearer mock:uid-ana:ana@test.com:unverified')
      .expect(204);
  });
});
