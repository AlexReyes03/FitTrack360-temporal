import { ConfigService } from '@nestjs/config';
import { createTokenVerifier } from '../../src/auth/auth.module';
import { FirebaseAdminTokenVerifier } from '../../src/auth/firebase-admin.verifier';
import { MockFirebaseTokenVerifier } from '../../src/auth/firebase-token.verifier';

/** Solo lee `values`: aislado de las variables del proceso que corre Jest. */
function config(values: Record<string, string>): ConfigService {
  return {
    get: (key: string) => values[key],
  } as unknown as ConfigService;
}

describe('createTokenVerifier (AUD-01)', () => {
  it.each(['mock', 'MOCK', ' mock '])(
    'usa el verifier mock con FIREBASE_AUTH_MODE=%j fuera de producción',
    (mode) => {
      expect(
        createTokenVerifier(
          config({ NODE_ENV: 'development', FIREBASE_AUTH_MODE: mode }),
        ),
      ).toBeInstanceOf(MockFirebaseTokenVerifier);
    },
  );

  it('usa el verifier mock con NODE_ENV=test', () => {
    expect(
      createTokenVerifier(
        config({ NODE_ENV: 'test', FIREBASE_AUTH_MODE: 'mock' }),
      ),
    ).toBeInstanceOf(MockFirebaseTokenVerifier);
  });

  it.each(['mock', ' MOCK '])(
    'se niega a crear el verifier mock con NODE_ENV=production (%j)',
    (mode) => {
      expect(() =>
        createTokenVerifier(
          config({ NODE_ENV: 'production', FIREBASE_AUTH_MODE: mode }),
        ),
      ).toThrow(/FIREBASE_AUTH_MODE=mock no está permitido/);
    },
  );

  it.each<Record<string, string>>([
    {},
    { FIREBASE_AUTH_MODE: '' },
    { FIREBASE_AUTH_MODE: 'admin' },
  ])('usa firebase-admin con %j', (values) => {
    expect(
      createTokenVerifier(config({ NODE_ENV: 'production', ...values })),
    ).toBeInstanceOf(FirebaseAdminTokenVerifier);
  });
});
