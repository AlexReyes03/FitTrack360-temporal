// Funciones puras del panel `pnpm dev` para Docker: arman los argumentos de
// `docker run` y leen los puertos publicados. No ejecutan nada, así que se
// prueban con `node --test` (scripts/__tests__/dev-menu.test.mjs).

export const PG_CONTAINER = 'fittrack-postgres';
export const PG_VOLUME = 'fittrack-pgdata';
export const PG_IMAGE = 'postgres:16';
export const PG_PORT = 5432;
export const API_CONTAINER = 'fittrack-api';
// Red propia del panel: la API llega a Postgres por el nombre del contenedor.
// Así funciona también en Linux, donde host-gateway no alcanza un puerto
// publicado solo en 127.0.0.1.
export const DEV_NETWORK = 'fittrack-dev';
export const LOOPBACK = '127.0.0.1';
export const DEFAULT_DATABASE_URL = 'postgresql://fittrack:fittrack@localhost:5432/fittrack';

const IPV4 = /^(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(\.(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$/;

/**
 * Interfaz donde se publica la API del panel. Igual que el compose:
 * `127.0.0.1` por defecto y `API_BIND_ADDRESS=0.0.0.0` solo para probar con un
 * teléfono físico por WiFi. Un valor que no sea IPv4 se ignora.
 */
export function resolveApiBindAddress(...candidates) {
  for (const candidate of candidates) {
    const value = String(candidate ?? '').trim();
    if (value === '') {
      continue;
    }
    return IPV4.test(value) ? { address: value, invalid: null } : { address: LOOPBACK, invalid: value };
  }
  return { address: LOOPBACK, invalid: null };
}

export function isLoopback(address) {
  return address === LOOPBACK || address === 'localhost' || address === '::1';
}

/**
 * Lee la columna Ports de `docker ps`, por ejemplo
 * `0.0.0.0:5432->5432/tcp, [::]:5432->5432/tcp` o `5432/tcp` (sin publicar).
 */
export function parsePorts(ports) {
  return String(ports ?? '')
    .split(',')
    .map((entry) => entry.trim())
    .map((entry) => entry.match(/^(?:\[?([^\]]*?)\]?:)?(\d+)(?:-\d+)?->(\d+)(?:-\d+)?\/(\w+)$/))
    .filter(Boolean)
    .map(([, hostIp, hostPort, containerPort, protocol]) => ({
      hostIp: hostIp || '0.0.0.0',
      hostPort: Number(hostPort),
      containerPort: Number(containerPort),
      protocol,
    }));
}

/** Bindings de un puerto del host. */
export function bindingsForHostPort(ports, hostPort) {
  return parsePorts(ports).filter((binding) => binding.hostPort === hostPort);
}

/** Bindings de ese puerto que no están en loopback (abiertos a la red). */
export function exposedBindings(ports, hostPort) {
  return bindingsForHostPort(ports, hostPort).filter((binding) => !isLoopback(binding.hostIp));
}

/**
 * Lo mismo, pero desde `docker inspect` (`.HostConfig.PortBindings`), que sí
 * existe con el contenedor detenido. Devuelve true si algún binding de
 * `containerPort` queda en todas las interfaces.
 */
export function inspectBindingsExposed(portBindings, containerPort) {
  const entries = portBindings?.[`${containerPort}/tcp`] ?? [];
  return entries.some((entry) => !isLoopback(entry?.HostIp || '0.0.0.0'));
}

/** true si el contenedor monta `volume` como datos de Postgres. */
export function mountsVolume(mounts, volume) {
  return (mounts ?? []).some(
    (mount) => mount?.Type === 'volume' && mount?.Name === volume && mount?.Destination === '/var/lib/postgresql/data',
  );
}

/**
 * Usuario, contraseña y base de Postgres a partir del DATABASE_URL del .env
 * (o del de .env.example). La contraseña ya no vive en el script.
 */
export function postgresCredentials(databaseUrl) {
  const fallback = new URL(DEFAULT_DATABASE_URL);
  let url;
  try {
    url = new URL(databaseUrl || DEFAULT_DATABASE_URL);
  } catch {
    url = fallback;
  }
  const database = decodeURIComponent(url.pathname.replace(/^\//, '')) || 'fittrack';
  return {
    user: decodeURIComponent(url.username) || decodeURIComponent(fallback.username),
    password: decodeURIComponent(url.password) || decodeURIComponent(fallback.password),
    database,
  };
}

/** `docker run` del Postgres del panel: solo en 127.0.0.1 y en la red propia. */
export function postgresRunArgs({
  container = PG_CONTAINER,
  network = DEV_NETWORK,
  volume = PG_VOLUME,
  hostPort = PG_PORT,
  image = PG_IMAGE,
  credentials,
}) {
  return [
    'run',
    '-d',
    '--name',
    container,
    '--network',
    network,
    '-p',
    `${LOOPBACK}:${hostPort}:${PG_PORT}`,
    '-e',
    `POSTGRES_USER=${credentials.user}`,
    '-e',
    `POSTGRES_PASSWORD=${credentials.password}`,
    '-e',
    `POSTGRES_DB=${credentials.database}`,
    '-v',
    `${volume}:/var/lib/postgresql/data`,
    image,
  ];
}

/**
 * DATABASE_URL que usa el contenedor de la API. Si apunta al host
 * (localhost/127.0.0.1), se cambia por `dbHost:5432`: el nombre del contenedor
 * de Postgres en la red propia o, para un Postgres ajeno al panel,
 * `host.docker.internal`.
 */
export function containerDatabaseUrl(databaseUrl, dbHost, dbPort = PG_PORT) {
  const value = String(databaseUrl || DEFAULT_DATABASE_URL).trim();
  return value.replace(/@(localhost|127\.0\.0\.1)(?::\d+)?(\/|\?|$)/, `@${dbHost}:${dbPort}$2`);
}

/** `docker run` de la API del panel. */
export function apiRunArgs({
  container = API_CONTAINER,
  network = DEV_NETWORK,
  envFile,
  extraEnv = [],
  databaseUrl,
  port,
  bindAddress = LOOPBACK,
  image,
}) {
  return [
    'run',
    '-d',
    '--name',
    container,
    '--network',
    network,
    ...(envFile ? ['--env-file', envFile] : []),
    ...extraEnv.flatMap(([name, value]) => ['-e', `${name}=${value}`]),
    '-e',
    `DATABASE_URL=${databaseUrl}`,
    '-e',
    `PORT=${port}`,
    '-p',
    `${bindAddress}:${port}:${port}`,
    // Respaldo para un Postgres que no es el del panel (macOS/Windows).
    '--add-host',
    'host.docker.internal:host-gateway',
    image,
  ];
}
