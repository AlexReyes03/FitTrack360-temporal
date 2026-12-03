#!/usr/bin/env node
// Prueba de integración de Flutter con un solo comando (QA-15, #342).
//
//   pnpm test:integration -- --device <id>
//
// 1. Levanta un PostgreSQL temporal en Docker (contenedor propio, puerto
//    propio, solo en 127.0.0.1) y aplica las migraciones.
// 2. Compila y arranca el API con FIREBASE_AUTH_MODE=mock en otro puerto.
// 3. Corre `flutter test integration_test` en el simulador o emulador.
// 4. Siempre detiene el API y borra el contenedor, pase o falle.
//
// No toca el Postgres (5432) ni el API (3000) del panel `pnpm dev`.
import { spawn, spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const API_DIR = path.join(ROOT, 'fit_track_api');
const APP_DIR = path.join(ROOT, 'fit_track_360');

export const DEFAULTS = Object.freeze({
  dbPort: 5466,
  apiPort: 3016,
  apiHost: 'localhost',
  target: 'integration_test',
});

const RESERVED_PORTS = new Set([3000, 5432]);

const USAGE =
  'Uso: pnpm test:integration -- --device <id> [--api-host <host>] ' +
  '[--api-port <n>] [--db-port <n>] [--target <archivo o carpeta>]\n' +
  'En el emulador de Android usa --api-host 10.0.2.2.';

function parsePort(value, flag) {
  const port = Number(value);
  if (!Number.isInteger(port) || port < 1024 || port > 65535) {
    throw new Error(`${flag} debe ser un puerto entre 1024 y 65535`);
  }
  if (RESERVED_PORTS.has(port)) {
    throw new Error(`${flag} ${port} es del panel pnpm dev; usa otro puerto`);
  }
  return port;
}

/** Lee los argumentos (ignora el `--` que agrega pnpm) y variables IT_*. */
export function parseIntegrationArgs(argv, env = {}) {
  const options = {
    device: env.IT_DEVICE || null,
    dbPort: env.IT_DB_PORT
      ? parsePort(env.IT_DB_PORT, 'IT_DB_PORT')
      : DEFAULTS.dbPort,
    apiPort: env.IT_API_PORT
      ? parsePort(env.IT_API_PORT, 'IT_API_PORT')
      : DEFAULTS.apiPort,
    apiHost: env.IT_API_HOST || DEFAULTS.apiHost,
    target: DEFAULTS.target,
  };
  const args = argv.filter((arg) => arg !== '--');
  for (let i = 0; i < args.length; i += 1) {
    const flag = args[i];
    const value = args[i + 1];
    const needsValue = () => {
      if (value === undefined || value.startsWith('--')) {
        throw new Error(`${flag} necesita un valor`);
      }
      i += 1;
      return value;
    };
    switch (flag) {
      case '--device':
      case '-d':
        options.device = needsValue();
        break;
      case '--api-host':
        options.apiHost = needsValue();
        break;
      case '--api-port':
        options.apiPort = parsePort(needsValue(), flag);
        break;
      case '--db-port':
        options.dbPort = parsePort(needsValue(), flag);
        break;
      case '--target':
        options.target = needsValue();
        break;
      default:
        throw new Error(`Opción desconocida: ${flag}\n${USAGE}`);
    }
  }
  if (!options.device) throw new Error(`Falta --device.\n${USAGE}`);
  if (options.dbPort === options.apiPort) {
    throw new Error('--db-port y --api-port deben ser distintos');
  }
  return options;
}

export const DB = Object.freeze({
  user: 'ft360it',
  password: 'ft360it',
  name: 'ft360_integration',
});

export function containerName(pid) {
  return `ft360-it-postgres-${pid}`;
}

export function databaseUrl(dbPort) {
  return `postgresql://${DB.user}:${DB.password}@127.0.0.1:${dbPort}/${DB.name}`;
}

/** `docker run` del Postgres temporal: solo loopback y sin volumen. */
export function postgresRunArgs(name, dbPort) {
  return [
    'run',
    '-d',
    '--rm',
    '--name',
    name,
    '-e',
    `POSTGRES_USER=${DB.user}`,
    '-e',
    `POSTGRES_PASSWORD=${DB.password}`,
    '-e',
    `POSTGRES_DB=${DB.name}`,
    '-p',
    `127.0.0.1:${dbPort}:5432`,
    'postgres:16-alpine',
  ];
}

/** Variables del API de prueba: auth mock, sin push ni USDA. */
export function apiEnv(baseEnv, { dbPort, apiPort, uploadDir }) {
  return {
    ...baseEnv,
    NODE_ENV: 'test',
    PORT: String(apiPort),
    DATABASE_URL: databaseUrl(dbPort),
    FIREBASE_AUTH_MODE: 'mock',
    FIREBASE_MESSAGING_MODE: 'disabled',
    UPLOAD_DIR: uploadDir,
    USDA_FDC_API_KEY: '',
  };
}

export function flutterTestArgs({ device, apiHost, apiPort, target }) {
  return [
    'test',
    target,
    '-d',
    device,
    `--dart-define=API_BASE_URL=http://${apiHost}:${apiPort}`,
  ];
}

function run(command, args, options = {}) {
  console.log(`\n$ ${command} ${args.join(' ')}`);
  const result = spawnSync(command, args, { stdio: 'inherit', ...options });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    throw new Error(`${command} terminó con código ${result.status}`);
  }
}

async function waitFor(check, label, timeoutMs) {
  const end = Date.now() + timeoutMs;
  while (Date.now() < end) {
    if (await check()) return;
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
  throw new Error(`${label} no respondió en ${timeoutMs / 1000} s`);
}

async function main() {
  const options = parseIntegrationArgs(process.argv.slice(2), process.env);
  const name = containerName(process.pid);
  const uploadDir = mkdtempSync(path.join(tmpdir(), 'ft360-it-uploads-'));
  const env = apiEnv(process.env, { ...options, uploadDir });
  let api = null;
  let exitCode = 1;
  try {
    run('docker', postgresRunArgs(name, options.dbPort));
    await waitFor(
      () =>
        spawnSync('docker', [
          'exec',
          name,
          'pg_isready',
          '-U',
          DB.user,
          '-d',
          DB.name,
        ]).status === 0,
      'PostgreSQL',
      60_000,
    );
    run('pnpm', ['run', 'prisma:generate'], { cwd: API_DIR, env });
    run('pnpm', ['exec', 'prisma', 'migrate', 'deploy'], { cwd: API_DIR, env });
    run('pnpm', ['run', 'build'], { cwd: API_DIR, env });

    console.log(`\n$ node dist/main.js (API en el puerto ${options.apiPort})`);
    api = spawn('node', ['dist/main.js'], { cwd: API_DIR, env, stdio: 'ignore' });
    const health = `http://127.0.0.1:${options.apiPort}/api/v1/health`;
    await waitFor(
      async () => {
        try {
          return (await fetch(health)).ok;
        } catch {
          return false;
        }
      },
      'El API',
      60_000,
    );

    run('flutter', flutterTestArgs(options), { cwd: APP_DIR });
    exitCode = 0;
  } catch (error) {
    console.error(`\nPrueba de integración: ${error.message}`);
  } finally {
    api?.kill('SIGTERM');
    spawnSync('docker', ['rm', '-f', name], { stdio: 'ignore' });
    rmSync(uploadDir, { recursive: true, force: true });
    console.log(`\nLimpieza: API detenido y contenedor ${name} borrado.`);
  }
  process.exit(exitCode);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main();
}
