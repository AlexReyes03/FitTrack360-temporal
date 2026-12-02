// Funciones puras de `db:backup` y `db:restore` (AUD-17): leen argumentos,
// resuelven a qué Postgres apuntan y describen el destino sin contraseña. No
// ejecutan nada, así que se prueban con `node --test`
// (scripts/__tests__/postgres-target.test.mjs en la raíz del repo).
//
// Usuario, base y contenedor por defecto salen del panel `pnpm dev`
// (scripts/dev-menu-docker.mjs), para que el menú y estos scripts apunten
// siempre a la misma base.

import {
  PG_CONTAINER,
  postgresCredentials,
} from '../../scripts/dev-menu-docker.mjs';

export { PG_CONTAINER };
export const COMPOSE_SERVICE = 'postgres';

const LOCAL_HOSTS = new Set(['localhost', '127.0.0.1', '::1', '[::1]']);

/**
 * Argumentos de los scripts:
 * `<dump> [--yes|-y] [--container <nombre> | --compose] [--db <base>] [--help|-h]`.
 * `--` (que agregan pnpm o npm) se ignora. Los errores se devuelven en
 * `errors` en lugar de lanzar.
 */
export function parseArgs(argv) {
  const options = {
    dump: null,
    yes: false,
    help: false,
    compose: false,
    container: null,
    db: null,
    errors: [],
  };
  const args = [...argv];
  while (args.length > 0) {
    const arg = args.shift();
    if (arg === '--') continue;
    if (arg === '--yes' || arg === '-y') {
      options.yes = true;
    } else if (arg === '--help' || arg === '-h') {
      options.help = true;
    } else if (arg === '--compose') {
      options.compose = true;
    } else if (arg === '--container' || arg === '--db') {
      const value = args.shift();
      if (!value || value.startsWith('-')) {
        options.errors.push(`${arg} necesita un valor`);
        if (value) args.unshift(value);
      } else if (arg === '--container') {
        options.container = value;
      } else {
        options.db = value;
      }
    } else if (arg.startsWith('-')) {
      options.errors.push(`Opción desconocida: ${arg}`);
    } else if (options.dump === null) {
      options.dump = arg;
    } else {
      options.errors.push(`Argumento de más: ${arg}`);
    }
  }
  if (options.compose && options.container) {
    options.errors.push('Usa --compose o --container, no ambos');
  }
  return options;
}

/** `DATABASE_URL` sin contraseña ni parámetros: `postgresql://user@host:port/db`. */
export function redactDatabaseUrl(databaseUrl) {
  if (!databaseUrl) return null;
  try {
    const url = new URL(databaseUrl);
    const user = url.username ? `${url.username}@` : '';
    return `${url.protocol}//${user}${url.host}${url.pathname}`;
  } catch {
    return '(DATABASE_URL no válida)';
  }
}

function databaseUrlParts(databaseUrl) {
  if (!databaseUrl) return null;
  try {
    const url = new URL(databaseUrl);
    return {
      host: url.hostname,
      user: decodeURIComponent(url.username),
      database: decodeURIComponent(url.pathname.replace(/^\//, '')),
    };
  } catch {
    return null;
  }
}

/**
 * Destino de backup/restore. Prioridad de la base: `--db`, `POSTGRES_DB`, la
 * base de `DATABASE_URL` y, al final, la del panel (`fittrack`). El usuario
 * sigue la misma regla con `POSTGRES_USER`. El servidor es el contenedor del
 * panel (`fittrack-postgres`) salvo `--container` o `--compose`.
 */
export function resolveTarget(options = {}, env = {}) {
  const defaults = postgresCredentials(undefined);
  const fromUrl = databaseUrlParts(env.DATABASE_URL);

  const pick = (candidates, fallback) =>
    candidates.find((candidate) => candidate.value) ?? {
      value: fallback,
      source: 'valor por defecto del panel pnpm dev',
    };

  const database = pick(
    [
      { value: options.db, source: '--db' },
      { value: env.POSTGRES_DB, source: 'POSTGRES_DB' },
      { value: fromUrl?.database, source: 'DATABASE_URL' },
    ],
    defaults.database,
  );
  const user = pick(
    [
      { value: env.POSTGRES_USER, source: 'POSTGRES_USER' },
      { value: fromUrl?.user, source: 'DATABASE_URL' },
    ],
    defaults.user,
  );

  const server = options.compose
    ? { kind: 'compose', name: COMPOSE_SERVICE }
    : {
        kind: 'container',
        name: options.container || env.POSTGRES_CONTAINER || PG_CONTAINER,
      };

  return {
    database: database.value,
    databaseSource: database.source,
    user: user.value,
    userSource: user.source,
    server,
    databaseUrl: redactDatabaseUrl(env.DATABASE_URL),
    databaseUrlIsRemote: fromUrl ? !LOCAL_HOSTS.has(fromUrl.host) : false,
  };
}

/** Prefijo de `docker` para ejecutar un comando dentro del Postgres destino. */
function dockerExecPrefix(server) {
  return server.kind === 'compose'
    ? ['compose', 'exec', '-T', server.name]
    : ['exec', '-i', server.name];
}

/** Argumentos de `docker` para `pg_restore --clean --if-exists`. */
export function restoreDockerArgs(target) {
  return [
    ...dockerExecPrefix(target.server),
    'pg_restore',
    '-U',
    target.user,
    '-d',
    target.database,
    '--clean',
    '--if-exists',
    '--no-owner',
    '--no-acl',
  ];
}

/** Argumentos de `docker` para `pg_dump -Fc`. */
export function backupDockerArgs(target) {
  return [
    ...dockerExecPrefix(target.server),
    'pg_dump',
    '-U',
    target.user,
    '-d',
    target.database,
    '-Fc',
  ];
}

/** Servidor legible: contenedor o servicio del compose. */
export function describeServer(server) {
  return server.kind === 'compose'
    ? `servicio "${server.name}" del compose de fit_track_api (docker compose exec)`
    : `contenedor Docker "${server.name}" (docker exec)`;
}

/** Líneas que describen el destino. Nunca incluyen la contraseña. */
export function describeTarget(target) {
  const lines = [
    `  Servidor: ${describeServer(target.server)}`,
    `  Base:     ${target.database}  (origen: ${target.databaseSource})`,
    `  Usuario:  ${target.user}  (origen: ${target.userSource})`,
  ];
  if (target.databaseUrl) {
    lines.push(`  DATABASE_URL: ${target.databaseUrl}`);
  }
  if (target.databaseUrlIsRemote) {
    lines.push(
      '  Aviso: DATABASE_URL apunta a un host que no es local. Este script NO se conecta ahí: ' +
        'actúa sobre el servidor Docker de arriba, con la base indicada.',
    );
  }
  return lines;
}

/** Plan completo de una restauración: qué se va a borrar y desde qué dump. */
export function describeRestore(target, dumpPath) {
  return [
    'Restauración de PostgreSQL',
    `  Dump:     ${dumpPath}`,
    ...describeTarget(target),
    `  Acción:   pg_restore --clean --if-exists sobre "${target.database}": borra y recrea las tablas y`,
    '            datos que trae el dump. Lo que haya ahora en esas tablas se pierde.',
  ];
}

/** true si la respuesta interactiva confirma la restauración. */
export function confirmationAccepted(answer, database) {
  return String(answer ?? '').trim() === database;
}

export const RESTORE_USAGE = [
  'Uso: pnpm run db:restore -- <ruta-al-dump.dump> [--yes] [--container <nombre> | --compose] [--db <base>]',
  '',
  '  --yes, -y          Restaura sin preguntar (necesario si no hay terminal interactiva).',
  '  --container <n>    Contenedor Docker de Postgres (por defecto el del panel: fittrack-postgres;',
  '                     también POSTGRES_CONTAINER).',
  '  --compose          Usa el servicio "postgres" del docker-compose de fit_track_api.',
  '  --db <base>        Base destino (si no: POSTGRES_DB, la de DATABASE_URL o "fittrack").',
  '',
  'Sin --yes y en una terminal interactiva, pide escribir el nombre de la base para confirmar.',
  'Sin --yes y sin terminal, solo muestra qué haría y no modifica nada.',
].join('\n');

export const BACKUP_USAGE = [
  'Uso: pnpm run db:backup [-- --container <nombre> | --compose] [--db <base>]',
  '',
  'Crea backups/fittrack-<fecha>.dump con pg_dump -Fc. Mismo destino por defecto que db:restore.',
].join('\n');
