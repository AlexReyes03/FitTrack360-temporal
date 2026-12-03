import {
  readRateLimitSettings,
  resolveTrustProxy,
} from '../common/rate-limit/rate-limit.config';
import { assertValidRequestTimeoutMs } from '../gateway/request-timeout.middleware';
import { resolveStorageDriverName } from '../storage/storage-driver';
import { resolveApiPort } from './port';

export type AppEnv = Record<string, unknown>;

function readTrimmed(env: AppEnv, key: string): string {
  const raw = env[key];
  if (typeof raw !== 'string') {
    return '';
  }
  return raw.trim();
}

function missing(name: string): never {
  throw new Error(`Falta la variable de entorno obligatoria: ${name}`);
}

function requireNonEmpty(env: AppEnv, name: string): string {
  const value = readTrimmed(env, name);
  if (value === '') {
    missing(name);
  }
  return value;
}

/** Normaliza un modo (`" MOCK "` → `"mock"`) igual que los factories. */
export function normalizeMode(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim().toLowerCase() : '';
}

export function isProductionEnv(nodeEnv: unknown): boolean {
  return normalizeMode(nodeEnv) === 'production';
}

/**
 * AUD-01: el verifier mock acepta cualquier `mock:<uid>:<email>` como token
 * válido. En producción eso permite suplantar usuarios, así que se rechaza.
 */
export function assertMockAllowed(
  variable: 'FIREBASE_AUTH_MODE' | 'FIREBASE_MESSAGING_MODE',
  nodeEnv: unknown,
): void {
  if (!isProductionEnv(nodeEnv)) {
    return;
  }
  const hint =
    variable === 'FIREBASE_AUTH_MODE'
      ? 'usa "admin" con credenciales de Firebase'
      : 'usa "admin", "disabled" o déjala vacía';
  throw new Error(
    `${variable}=mock no está permitido con NODE_ENV=production: ${hint}. ` +
      'El modo mock solo es para development y test.',
  );
}

function resolveAuthMode(env: AppEnv): 'admin' | 'mock' {
  const mode = normalizeMode(env.FIREBASE_AUTH_MODE);
  if (mode === '' || mode === 'admin') {
    return 'admin';
  }
  if (mode === 'mock') {
    assertMockAllowed('FIREBASE_AUTH_MODE', env.NODE_ENV);
    return 'mock';
  }
  throw new Error('FIREBASE_AUTH_MODE inválido: usa "admin" o "mock"');
}

/**
 * Valores desconocidos los resuelve el factory de push como `disabled`; aquí
 * solo se bloquea `mock` explícito en producción (vacío hereda auth, que ya
 * se validó).
 */
function checkMessagingMode(env: AppEnv): void {
  if (normalizeMode(env.FIREBASE_MESSAGING_MODE) === 'mock') {
    assertMockAllowed('FIREBASE_MESSAGING_MODE', env.NODE_ENV);
  }
}

function requireFirebaseAdmin(env: AppEnv): void {
  requireNonEmpty(env, 'FIREBASE_PROJECT_ID');

  const credentialsPath = readTrimmed(env, 'GOOGLE_APPLICATION_CREDENTIALS');
  if (credentialsPath !== '') {
    return;
  }

  requireNonEmpty(env, 'FIREBASE_CLIENT_EMAIL');
  requireNonEmpty(env, 'FIREBASE_PRIVATE_KEY');
}

export function validateEnv(env: AppEnv): AppEnv {
  requireNonEmpty(env, 'DATABASE_URL');
  resolveApiPort(typeof env.PORT === 'string' ? env.PORT : undefined);
  readRateLimitSettings(env);
  assertValidRequestTimeoutMs(
    typeof env.REQUEST_TIMEOUT_MS === 'string'
      ? env.REQUEST_TIMEOUT_MS
      : undefined,
  );
  resolveTrustProxy(
    typeof env.TRUST_PROXY === 'string' ? env.TRUST_PROXY : undefined,
  );

  if (resolveStorageDriverName(env.STORAGE_DRIVER) === 's3') {
    requireNonEmpty(env, 'S3_BUCKET');
  }

  const authMode = resolveAuthMode(env);
  checkMessagingMode(env);
  if (authMode === 'admin') {
    requireFirebaseAdmin(env);
  }

  return env;
}
