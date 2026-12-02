import { UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { FirebaseAdminTokenVerifier } from '../../src/auth/firebase-admin.verifier';
import { __resetFirebaseAdminApp } from '../support/firebase-admin/app';
import {
  __resetFirebaseAdminAuth,
  __setDeleteUser,
  __setVerifyIdToken,
} from '../support/firebase-admin/auth';

describe('FirebaseAdminTokenVerifier', () => {
  beforeEach(() => {
    __resetFirebaseAdminApp();
    __resetFirebaseAdminAuth();
  });

  afterEach(() => {
    __resetFirebaseAdminApp();
    __resetFirebaseAdminAuth();
  });

  function createVerifier(): FirebaseAdminTokenVerifier {
    return new FirebaseAdminTokenVerifier(
      new ConfigService({
        FIREBASE_PROJECT_ID: 'demo-project',
        FIREBASE_CLIENT_EMAIL: 'demo@demo-project.iam.gserviceaccount.com',
        FIREBASE_PRIVATE_KEY:
          '-----BEGIN PRIVATE KEY-----\\nMIIE\\n-----END PRIVATE KEY-----\\n',
      }),
    );
  }

  it('pasa checkRevoked=true a auth.verifyIdToken', async () => {
    const calls: Array<{ token: string; checkRevoked?: boolean }> = [];
    __setVerifyIdToken(async (idToken, checkRevoked) => {
      calls.push({ token: idToken, checkRevoked });
      return { uid: 'uid-1', email: 'ana@test.com', email_verified: true };
    });

    const verifier = createVerifier();
    const result = await verifier.verifyIdToken('id-token-demo');

    expect(result).toEqual({
      uid: 'uid-1',
      email: 'ana@test.com',
      emailVerified: true,
    });
    expect(calls).toEqual([{ token: 'id-token-demo', checkRevoked: true }]);
  });

  it('rechaza tokens revocados como UnauthorizedException', async () => {
    __setVerifyIdToken(async () => {
      throw Object.assign(new Error('Firebase ID token has been revoked.'), {
        code: 'auth/id-token-revoked',
      });
    });

    const verifier = createVerifier();
    await expect(
      verifier.verifyIdToken('revoked-token'),
    ).rejects.toBeInstanceOf(UnauthorizedException);
  });

  describe('AUD-02: claim email_verified', () => {
    it('expone emailVerified=true cuando Firebase firmó el correo como verificado', async () => {
      __setVerifyIdToken(async () => ({
        uid: 'uid-1',
        email: 'ana@test.com',
        email_verified: true,
      }));

      await expect(
        createVerifier().verifyIdToken('token-verificado'),
      ).resolves.toMatchObject({ emailVerified: true });
    });

    it('expone emailVerified=false cuando el correo no está verificado', async () => {
      __setVerifyIdToken(async () => ({
        uid: 'uid-1',
        email: 'victima@test.com',
        email_verified: false,
      }));

      await expect(
        createVerifier().verifyIdToken('token-sin-verificar'),
      ).resolves.toMatchObject({ emailVerified: false });
    });

    it('trata la ausencia del claim como correo no verificado', async () => {
      __setVerifyIdToken(async () => ({
        uid: 'uid-1',
        email: 'ana@test.com',
      }));

      await expect(
        createVerifier().verifyIdToken('token-sin-claim'),
      ).resolves.toMatchObject({ emailVerified: false });
    });
  });

  it('QA-06: trata auth/user-not-found al borrar como identidad ya eliminada', async () => {
    __setDeleteUser(async () => {
      throw Object.assign(new Error('There is no user record.'), {
        code: 'auth/user-not-found',
      });
    });

    await expect(createVerifier().deleteUser('uid-borrado')).resolves.toBe(
      undefined,
    );
  });

  it('QA-06: propaga cualquier otro fallo de deleteUser', async () => {
    __setDeleteUser(async () => {
      throw Object.assign(new Error('Quota exceeded'), {
        code: 'auth/quota-exceeded',
      });
    });

    await expect(createVerifier().deleteUser('uid-1')).rejects.toThrow(
      'Quota exceeded',
    );
  });
});
