import {
  RATE_LIMIT_DEFAULTS,
  readRateLimitSettings,
  resolveTrustProxy,
} from '../../src/common/rate-limit/rate-limit.config';
import { validateEnv } from '../../src/config/env';

describe('readRateLimitSettings (AUD-03)', () => {
  it('usa los defaults cuando no hay variables', () => {
    expect(readRateLimitSettings({})).toEqual(RATE_LIMIT_DEFAULTS);
    expect(RATE_LIMIT_DEFAULTS).toEqual({
      global: { limit: 300, ttlMs: 60_000 },
      auth: { limit: 20, ttlMs: 60_000 },
      authRegister: { limit: 10, ttlMs: 60_000 },
      foodsPerUser: { limit: 30, ttlMs: 60_000 },
      uploadsPerUser: { limit: 20, ttlMs: 600_000 },
    });
  });

  it('lee límites y ventanas de las variables de entorno', () => {
    const settings = readRateLimitSettings({
      RATE_LIMIT_TTL_SECONDS: '30',
      RATE_LIMIT_GLOBAL: '500',
      RATE_LIMIT_AUTH: '7',
      RATE_LIMIT_AUTH_REGISTER: ' 3 ',
      RATE_LIMIT_FOODS_PER_USER: '12',
      RATE_LIMIT_UPLOADS_PER_USER: '4',
      RATE_LIMIT_UPLOADS_TTL_SECONDS: '120',
    });

    expect(settings).toEqual({
      global: { limit: 500, ttlMs: 30_000 },
      auth: { limit: 7, ttlMs: 30_000 },
      authRegister: { limit: 3, ttlMs: 30_000 },
      foodsPerUser: { limit: 12, ttlMs: 30_000 },
      uploadsPerUser: { limit: 4, ttlMs: 120_000 },
    });
  });

  it.each(['0', '-1', '1.5', 'abc'])(
    'rechaza un valor no entero positivo (%s)',
    (value) => {
      expect(() => readRateLimitSettings({ RATE_LIMIT_AUTH: value })).toThrow(
        /RATE_LIMIT_AUTH inválido/,
      );
    },
  );

  it('validateEnv falla al arrancar si un límite es inválido', () => {
    expect(() =>
      validateEnv({
        DATABASE_URL: 'postgresql://fittrack:fittrack@localhost:5432/fittrack',
        FIREBASE_AUTH_MODE: 'mock',
        RATE_LIMIT_GLOBAL: 'mucho',
      }),
    ).toThrow(/RATE_LIMIT_GLOBAL inválido/);
  });
});

describe('resolveTrustProxy (AUD-03)', () => {
  it('no confía en proxies por defecto', () => {
    expect(resolveTrustProxy(undefined)).toBe(false);
    expect(resolveTrustProxy('')).toBe(false);
    expect(resolveTrustProxy('false')).toBe(false);
  });

  it('acepta número de saltos o lista de subredes', () => {
    expect(resolveTrustProxy('1')).toBe(1);
    expect(resolveTrustProxy('loopback, 10.0.0.0/8')).toBe(
      'loopback, 10.0.0.0/8',
    );
  });

  it('rechaza true porque permite falsificar X-Forwarded-For', () => {
    expect(() => resolveTrustProxy('true')).toThrow(/TRUST_PROXY/);
    expect(() =>
      validateEnv({
        DATABASE_URL: 'postgresql://fittrack:fittrack@localhost:5432/fittrack',
        FIREBASE_AUTH_MODE: 'mock',
        TRUST_PROXY: 'true',
      }),
    ).toThrow(/TRUST_PROXY/);
  });
});
