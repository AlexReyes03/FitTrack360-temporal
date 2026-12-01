/**
 * Límites de peticiones (AUD-03, decisión A-08 en docs/specs/04-arquitectura.md).
 * Todos se pueden cambiar con variables de entorno sin tocar código.
 */
export interface RateLimitRule {
  limit: number;
  ttlMs: number;
}

export interface RateLimitSettings {
  /** Toda la API, por IP. */
  global: RateLimitRule;
  /** `/auth/*` (session, logout, password-changed), por IP. */
  auth: RateLimitRule;
  /** `/auth/register`, por IP: frena la enumeración de usernames. */
  authRegister: RateLimitRule;
  /** `/foods/search`, por usuario: protege la cuota compartida de USDA. */
  foodsPerUser: RateLimitRule;
  /** Subidas (`POST /storage/files`, `POST /photos`), por usuario. */
  uploadsPerUser: RateLimitRule;
}

type Env = Record<string, unknown>;

const SECOND_MS = 1000;

export const RATE_LIMIT_DEFAULTS: RateLimitSettings = {
  global: { limit: 300, ttlMs: 60 * SECOND_MS },
  auth: { limit: 20, ttlMs: 60 * SECOND_MS },
  authRegister: { limit: 10, ttlMs: 60 * SECOND_MS },
  foodsPerUser: { limit: 30, ttlMs: 60 * SECOND_MS },
  uploadsPerUser: { limit: 20, ttlMs: 600 * SECOND_MS },
};

const POSITIVE_INT = /^\d+$/;

function readPositiveInt(env: Env, name: string, fallback: number): number {
  const raw = env[name];
  if (raw === undefined || raw === null) return fallback;
  const text = String(raw).trim();
  if (text === '') return fallback;
  const value = POSITIVE_INT.test(text) ? Number(text) : Number.NaN;
  if (!Number.isSafeInteger(value) || value < 1) {
    throw new Error(
      `${name} inválido: "${text}". Usa un entero mayor que 0 (por defecto ${fallback}).`,
    );
  }
  return value;
}

/**
 * Lee los límites de `env` (por defecto `process.env`, que ConfigModule llena
 * desde `.env`). Se llama en cada petición, así que es barato y siempre refleja
 * el entorno; `validateEnv` lo llama al arrancar para fallar temprano.
 */
export function readRateLimitSettings(
  env: Env = process.env,
): RateLimitSettings {
  const d = RATE_LIMIT_DEFAULTS;
  const ttlMs =
    readPositiveInt(env, 'RATE_LIMIT_TTL_SECONDS', d.global.ttlMs / SECOND_MS) *
    SECOND_MS;
  const uploadsTtlMs =
    readPositiveInt(
      env,
      'RATE_LIMIT_UPLOADS_TTL_SECONDS',
      d.uploadsPerUser.ttlMs / SECOND_MS,
    ) * SECOND_MS;

  return {
    global: {
      limit: readPositiveInt(env, 'RATE_LIMIT_GLOBAL', d.global.limit),
      ttlMs,
    },
    auth: {
      limit: readPositiveInt(env, 'RATE_LIMIT_AUTH', d.auth.limit),
      ttlMs,
    },
    authRegister: {
      limit: readPositiveInt(
        env,
        'RATE_LIMIT_AUTH_REGISTER',
        d.authRegister.limit,
      ),
      ttlMs,
    },
    foodsPerUser: {
      limit: readPositiveInt(
        env,
        'RATE_LIMIT_FOODS_PER_USER',
        d.foodsPerUser.limit,
      ),
      ttlMs,
    },
    uploadsPerUser: {
      limit: readPositiveInt(
        env,
        'RATE_LIMIT_UPLOADS_PER_USER',
        d.uploadsPerUser.limit,
      ),
      ttlMs: uploadsTtlMs,
    },
  };
}

/**
 * Valor de `trust proxy` de Express a partir de `TRUST_PROXY`.
 * - vacío o `false`: no confía en `X-Forwarded-For` (default; despliegue directo).
 * - número: saltos de proxy de confianza (p. ej. `1` detrás de un balanceador).
 * - texto: lista de IP/subredes o presets de Express (`loopback`, `uniquelocal`).
 * `true` se rechaza: haría que cualquier cliente eligiera su IP con
 * `X-Forwarded-For` y evadiera el límite por IP.
 */
export function resolveTrustProxy(
  value: string | undefined,
): false | number | string {
  const raw = value?.trim() ?? '';
  if (raw === '' || raw.toLowerCase() === 'false') return false;
  if (raw.toLowerCase() === 'true') {
    throw new Error(
      'TRUST_PROXY=true no está permitido: deja que cualquier cliente falsifique su IP con X-Forwarded-For. Usa el número de proxies (p. ej. 1) o sus subredes.',
    );
  }
  if (POSITIVE_INT.test(raw)) return Number(raw);
  return raw;
}
