import { validateEnv } from '../../src/config/env';

const SECRET_PASSWORD = 'super-secret-password-xyz';
const SECRET_KEY =
  '-----BEGIN PRIVATE KEY-----\nfake\n-----END PRIVATE KEY-----';

function validAdminEnv(
  overrides: Record<string, string> = {},
): Record<string, unknown> {
  return {
    DATABASE_URL: `postgresql://fittrack:${SECRET_PASSWORD}@localhost:5432/fittrack`,
    FIREBASE_AUTH_MODE: 'admin',
    FIREBASE_PROJECT_ID: 'fittrack-test',
    FIREBASE_CLIENT_EMAIL: 'sa@fittrack-test.iam.gserviceaccount.com',
    FIREBASE_PRIVATE_KEY: SECRET_KEY,
    ...overrides,
  };
}

const MOCK_DATABASE_URL =
  'postgresql://fittrack:fittrack@localhost:5432/fittrack';

function mockEnv(
  overrides: Record<string, string> = {},
): Record<string, unknown> {
  return {
    DATABASE_URL: MOCK_DATABASE_URL,
    FIREBASE_AUTH_MODE: 'mock',
    ...overrides,
  };
}

describe('validateEnv (W12-14)', () => {
  it('acepta un entorno admin completo', () => {
    expect(validateEnv(validAdminEnv())).toMatchObject({
      FIREBASE_AUTH_MODE: 'admin',
      FIREBASE_PROJECT_ID: 'fittrack-test',
    });
  });

  it('acepta mock sin credenciales Firebase', () => {
    expect(
      validateEnv({
        DATABASE_URL: 'postgresql://fittrack:fittrack@localhost:5432/fittrack',
        FIREBASE_AUTH_MODE: 'mock',
      }),
    ).toMatchObject({ FIREBASE_AUTH_MODE: 'mock' });
  });

  it('acepta admin con GOOGLE_APPLICATION_CREDENTIALS en lugar de email/key', () => {
    expect(
      validateEnv({
        DATABASE_URL: 'postgresql://fittrack:fittrack@localhost:5432/fittrack',
        FIREBASE_AUTH_MODE: 'admin',
        FIREBASE_PROJECT_ID: 'fittrack-test',
        GOOGLE_APPLICATION_CREDENTIALS: '/tmp/sa.json',
      }),
    ).toMatchObject({ FIREBASE_PROJECT_ID: 'fittrack-test' });
  });

  it('falla nombrando DATABASE_URL cuando falta', () => {
    expect(() =>
      validateEnv({
        FIREBASE_AUTH_MODE: 'mock',
      }),
    ).toThrow(/DATABASE_URL/);
  });

  it('falla nombrando FIREBASE_PROJECT_ID en modo admin', () => {
    expect(() =>
      validateEnv(
        validAdminEnv({
          FIREBASE_PROJECT_ID: '',
        }),
      ),
    ).toThrow(/FIREBASE_PROJECT_ID/);
  });

  it('falla nombrando FIREBASE_CLIENT_EMAIL cuando falta en admin', () => {
    const env = validAdminEnv();
    delete env.FIREBASE_CLIENT_EMAIL;
    expect(() => validateEnv(env)).toThrow(/FIREBASE_CLIENT_EMAIL/);
  });

  it('rechaza FIREBASE_AUTH_MODE desconocido', () => {
    expect(() =>
      validateEnv({
        DATABASE_URL: 'postgresql://fittrack:fittrack@localhost:5432/fittrack',
        FIREBASE_AUTH_MODE: 'production',
      }),
    ).toThrow(/FIREBASE_AUTH_MODE/);
  });

  it('no incluye secretos en el mensaje de error', () => {
    let message = '';
    try {
      validateEnv(
        validAdminEnv({
          FIREBASE_PROJECT_ID: '',
        }),
      );
    } catch (error: unknown) {
      message = error instanceof Error ? error.message : String(error);
    }
    expect(message).toContain('FIREBASE_PROJECT_ID');
    expect(message).not.toContain(SECRET_PASSWORD);
    expect(message).not.toContain(SECRET_KEY);
    expect(message).not.toContain('BEGIN PRIVATE KEY');
  });

  describe('AUD-01: FIREBASE_AUTH_MODE=mock en producción', () => {
    it('falla al arrancar con NODE_ENV=production y FIREBASE_AUTH_MODE=mock', () => {
      expect(() => validateEnv(mockEnv({ NODE_ENV: 'production' }))).toThrow(
        /FIREBASE_AUTH_MODE=mock no está permitido con NODE_ENV=production/,
      );
    });

    it.each(['MOCK', ' mock ', ' MOCK ', 'Mock\t'])(
      'falla en producción con la variante de mayúsculas/espacios %j',
      (mode) => {
        expect(() =>
          validateEnv(
            mockEnv({ NODE_ENV: 'production', FIREBASE_AUTH_MODE: mode }),
          ),
        ).toThrow(/FIREBASE_AUTH_MODE=mock no está permitido/);
      },
    );

    it.each([' production ', 'PRODUCTION', 'Production'])(
      'trata NODE_ENV=%j como producción',
      (nodeEnv) => {
        expect(() => validateEnv(mockEnv({ NODE_ENV: nodeEnv }))).toThrow(
          /FIREBASE_AUTH_MODE=mock no está permitido/,
        );
      },
    );

    it.each(['development', 'test'])(
      'acepta mock con NODE_ENV=%s',
      (nodeEnv) => {
        expect(validateEnv(mockEnv({ NODE_ENV: nodeEnv }))).toMatchObject({
          FIREBASE_AUTH_MODE: 'mock',
          NODE_ENV: nodeEnv,
        });
      },
    );

    it.each(['MOCK', ' mock '])(
      'acepta la variante %j de mock fuera de producción',
      (mode) => {
        expect(
          validateEnv(
            mockEnv({ NODE_ENV: 'development', FIREBASE_AUTH_MODE: mode }),
          ),
        ).toMatchObject({ FIREBASE_AUTH_MODE: mode });
      },
    );

    it('acepta admin completo con NODE_ENV=production', () => {
      expect(
        validateEnv(validAdminEnv({ NODE_ENV: 'production' })),
      ).toMatchObject({ FIREBASE_AUTH_MODE: 'admin', NODE_ENV: 'production' });
    });

    it('FIREBASE_AUTH_MODE vacío en producción resuelve admin, nunca mock', () => {
      expect(() =>
        validateEnv(
          mockEnv({ NODE_ENV: 'production', FIREBASE_AUTH_MODE: '' }),
        ),
      ).toThrow(/FIREBASE_PROJECT_ID/);
      expect(
        validateEnv(
          validAdminEnv({ NODE_ENV: 'production', FIREBASE_AUTH_MODE: '  ' }),
        ),
      ).toMatchObject({ NODE_ENV: 'production' });
    });

    it.each(['mock', ' MOCK '])(
      'falla con FIREBASE_MESSAGING_MODE=%j en producción',
      (mode) => {
        expect(() =>
          validateEnv(
            validAdminEnv({
              NODE_ENV: 'production',
              FIREBASE_MESSAGING_MODE: mode,
            }),
          ),
        ).toThrow(
          /FIREBASE_MESSAGING_MODE=mock no está permitido con NODE_ENV=production/,
        );
      },
    );

    it.each(['', 'admin', 'disabled'])(
      'acepta FIREBASE_MESSAGING_MODE=%j en producción',
      (mode) => {
        expect(
          validateEnv(
            validAdminEnv({
              NODE_ENV: 'production',
              FIREBASE_MESSAGING_MODE: mode,
            }),
          ),
        ).toMatchObject({ NODE_ENV: 'production' });
      },
    );

    it('acepta FIREBASE_MESSAGING_MODE=mock fuera de producción', () => {
      expect(
        validateEnv(
          validAdminEnv({
            NODE_ENV: 'development',
            FIREBASE_MESSAGING_MODE: 'mock',
          }),
        ),
      ).toMatchObject({ FIREBASE_MESSAGING_MODE: 'mock' });
    });

    it('el mensaje de producción no incluye secretos', () => {
      let message = '';
      try {
        validateEnv(
          validAdminEnv({ NODE_ENV: 'production', FIREBASE_AUTH_MODE: 'mock' }),
        );
      } catch (error: unknown) {
        message = error instanceof Error ? error.message : String(error);
      }
      expect(message).toContain('FIREBASE_AUTH_MODE');
      expect(message).not.toContain(SECRET_PASSWORD);
      expect(message).not.toContain(SECRET_KEY);
    });
  });

  describe('AUD-11: REQUEST_TIMEOUT_MS', () => {
    it.each(['', '30000', ' 45000 '])('acepta %p', (value) => {
      expect(() =>
        validateEnv(mockEnv({ REQUEST_TIMEOUT_MS: value })),
      ).not.toThrow();
    });

    it.each(['30s', '0', '-5', '1.5', 'abc'])(
      'falla al arrancar con "%s" nombrando la variable',
      (value) => {
        expect(() =>
          validateEnv(mockEnv({ REQUEST_TIMEOUT_MS: value })),
        ).toThrow(`REQUEST_TIMEOUT_MS inválido: "${value}"`);
      },
    );
  });

  describe('NUBE-01: STORAGE_DRIVER', () => {
    it.each(['', 'local', ' LOCAL '])('acepta %p sin S3_BUCKET', (value) => {
      expect(() =>
        validateEnv(mockEnv({ STORAGE_DRIVER: value })),
      ).not.toThrow();
    });

    it('acepta s3 con S3_BUCKET', () => {
      expect(() =>
        validateEnv(
          mockEnv({ STORAGE_DRIVER: 's3', S3_BUCKET: 'fittrack360-files' }),
        ),
      ).not.toThrow();
    });

    it('falla al arrancar con s3 sin S3_BUCKET', () => {
      expect(() => validateEnv(mockEnv({ STORAGE_DRIVER: 's3' }))).toThrow(
        'Falta la variable de entorno obligatoria: S3_BUCKET',
      );
    });

    it('falla al arrancar con un driver desconocido', () => {
      expect(() => validateEnv(mockEnv({ STORAGE_DRIVER: 'gcs' }))).toThrow(
        'STORAGE_DRIVER inválido',
      );
    });
  });
});
