// Crea un dump `-Fc` en backups/. Usa el mismo destino que restore-postgres
// (AUD-17): por defecto el Postgres y la base del panel `pnpm dev`.
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  BACKUP_USAGE,
  backupDockerArgs,
  describeTarget,
  parseArgs,
  resolveTarget,
} from './postgres-target.mjs';

const apiRoot = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
);
const backupsDir = path.join(apiRoot, 'backups');

const envFile = path.join(apiRoot, '.env');
if (existsSync(envFile)) process.loadEnvFile(envFile);

const options = parseArgs(process.argv.slice(2));
if (options.help) {
  console.log(BACKUP_USAGE);
  process.exit(0);
}
if (options.errors.length > 0 || options.dump || options.yes) {
  for (const error of options.errors) console.error(error);
  console.error(BACKUP_USAGE);
  process.exit(1);
}

const target = resolveTarget(options, process.env);
console.log(['Respaldo de PostgreSQL', ...describeTarget(target)].join('\n'));

function stamp() {
  const now = new Date();
  const pad = (n) => String(n).padStart(2, '0');
  return (
    `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}` +
    `-${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`
  );
}

const result = spawnSync('docker', backupDockerArgs(target), {
  cwd: apiRoot,
  encoding: 'buffer',
  maxBuffer: 1024 * 1024 * 512,
});

if (result.error || result.status !== 0) {
  console.error(
    result.stderr?.toString('utf8') || result.error?.message || 'pg_dump falló',
  );
  process.exit(result.status ?? 1);
}

mkdirSync(backupsDir, { recursive: true });
const outFile = path.join(backupsDir, `fittrack-${stamp()}.dump`);
writeFileSync(outFile, result.stdout);
console.log(`Respaldo creado: ${outFile}`);
