import { INestApplication } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { App } from 'supertest/types';
import { APP_HTTP_OPTIONS, configureApp } from '../../src/app.setup';
import {
  FIREBASE_TOKEN_VERIFIER,
  MockFirebaseTokenVerifier,
} from '../../src/auth/firebase-token.verifier';
import { PrismaService } from '../../src/prisma/prisma.service';
import { PrivacyModule } from '../../src/privacy/privacy.module';
import { StorageService } from '../../src/storage/storage.service';
import {
  createPendingIdentityTable,
  firebaseError,
} from '../auth/identity-deletion.fakes';

interface Account {
  id: string;
  firebaseUid: string;
  email: string;
  username: string;
  displayName: string;
  privacyConsentAt: Date;
  privacyNoticeVersion: string;
}

const ANA_TOKEN = 'mock:firebase-ana:ana@test.com';

/** Prisma en memoria con User y PendingIdentityDeletion. */
function createStore() {
  const accounts: Account[] = [
    {
      id: 'user-ana',
      firebaseUid: 'firebase-ana',
      email: 'ana@test.com',
      username: 'ana',
      displayName: 'Ana',
      privacyConsentAt: new Date(),
      privacyNoticeVersion: '2',
    },
  ];
  const matches =
    (
      where: Partial<
        Pick<Account, 'id' | 'firebaseUid' | 'email' | 'username'>
      >,
    ) =>
    (a: Account) =>
      (where.id !== undefined && a.id === where.id) ||
      (where.firebaseUid !== undefined &&
        a.firebaseUid === where.firebaseUid) ||
      (where.email !== undefined && a.email === where.email) ||
      (where.username !== undefined && a.username === where.username);
  const store = {
    accounts,
    pendingIdentityDeletion: createPendingIdentityTable(),
    user: {
      findUnique: ({ where }: { where: Partial<Account> }) =>
        Promise.resolve(accounts.find(matches(where)) ?? null),
      create: ({ data }: { data: Omit<Account, 'id'> }) => {
        const account = { id: `user-${accounts.length + 10}`, ...data };
        accounts.push(account);
        return Promise.resolve(account);
      },
      delete: ({ where }: { where: { id: string } }) => {
        const index = accounts.findIndex((a) => a.id === where.id);
        if (index < 0) return Promise.reject(new Error('No existe'));
        return Promise.resolve(accounts.splice(index, 1)[0]);
      },
    },
    $transaction: <T>(fn: (tx: unknown) => Promise<T>) => fn(store),
  };
  return store;
}

describe('Eliminación de cuenta con identidad pendiente (QA-06)', () => {
  let app: INestApplication<App>;
  let store: ReturnType<typeof createStore>;
  let firebaseDown: boolean;
  let deletedIdentities: string[];

  beforeEach(async () => {
    store = createStore();
    firebaseDown = false;
    deletedIdentities = [];
    const verifier = new MockFirebaseTokenVerifier();
    verifier.deleteUser = async (uid: string) => {
      if (firebaseDown) throw firebaseError('auth/internal-error');
      deletedIdentities.push(uid);
    };
    const storage = {
      stageUserRemoval: async () => ({
        commit: async () => undefined,
        rollback: async () => undefined,
      }),
    };

    const moduleRef = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({
          isGlobal: true,
          ignoreEnvFile: true,
          load: [
            () => ({ FIREBASE_AUTH_MODE: 'mock', SMTP_HOST: 'localhost' }),
          ],
        }),
        PrivacyModule,
      ],
    })
      .overrideProvider(PrismaService)
      .useValue(store)
      .overrideProvider(FIREBASE_TOKEN_VERIFIER)
      .useValue(verifier)
      .overrideProvider(StorageService)
      .useValue(storage)
      .compile();
    app =
      moduleRef.createNestApplication<INestApplication<App>>(APP_HTTP_OPTIONS);
    configureApp(app);
    await app.init();
  });

  afterEach(async () => {
    await app.close();
  });

  const server = () => app.getHttpServer();

  it('responde 204 cuando borra datos e identidad', async () => {
    await request(server())
      .delete('/api/v1/users/me')
      .set('Authorization', `Bearer ${ANA_TOKEN}`)
      .expect(204);
    expect(store.accounts).toHaveLength(0);
    expect(deletedIdentities).toEqual(['firebase-ana']);
    expect(store.pendingIdentityDeletion.rows).toEqual([]);
  });

  it('responde 202 con identityDeletion pending si Firebase falla y la ruta legacy también', async () => {
    firebaseDown = true;
    const response = await request(server())
      .delete('/api/v1/privacy/user-ana')
      .set('Authorization', `Bearer ${ANA_TOKEN}`)
      .expect(202);
    expect(response.body).toEqual({ identityDeletion: 'pending' });
    expect(store.accounts).toHaveLength(0);
    expect(store.pendingIdentityDeletion.rows).toHaveLength(1);
  });

  it('la identidad pendiente se borra en la siguiente /auth/session', async () => {
    firebaseDown = true;
    await request(server())
      .delete('/api/v1/users/me')
      .set('Authorization', `Bearer ${ANA_TOKEN}`)
      .expect(202);

    firebaseDown = false;
    const response = await request(server())
      .post('/api/v1/auth/session')
      .set('Authorization', `Bearer ${ANA_TOKEN}`)
      .expect(401);
    expect(response.body.message).toBe('Cuenta eliminada');
    expect(deletedIdentities).toEqual(['firebase-ana']);
    expect(store.pendingIdentityDeletion.rows).toEqual([]);
  });

  it('una identidad huérfana puede crear su perfil de nuevo con el mismo correo', async () => {
    firebaseDown = true;
    await request(server())
      .delete('/api/v1/users/me')
      .set('Authorization', `Bearer ${ANA_TOKEN}`)
      .expect(202);

    const session = await request(server())
      .post('/api/v1/auth/session')
      .set('Authorization', `Bearer ${ANA_TOKEN}`)
      .expect(401);
    expect(session.body.message).toBe('Usuario no sincronizado');

    const created = await request(server())
      .post('/api/v1/auth/register')
      .set('Authorization', `Bearer ${ANA_TOKEN}`)
      .send({
        username: 'ana',
        displayName: 'Ana',
        privacyConsent: true,
        privacyNoticeVersion: '2',
      })
      .expect(201);
    expect(created.body).toMatchObject({
      email: 'ana@test.com',
      firebaseUid: 'firebase-ana',
    });
    expect(store.pendingIdentityDeletion.rows).toEqual([]);

    await request(server())
      .post('/api/v1/auth/session')
      .set('Authorization', `Bearer ${ANA_TOKEN}`)
      .expect(200);
  });
});
