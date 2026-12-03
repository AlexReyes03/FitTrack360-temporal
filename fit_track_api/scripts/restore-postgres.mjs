// Restaura un dump de PostgreSQL (AUD-17). Antes de tocar nada muestra el
// servidor y la base destino (sin contraseña) y exige `--yes` o escribir el
// nombre de la base en una terminal interactiva. Sin `--yes` y sin terminal
// solo explica qué haría.
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync, statSync } from 'node:fs';
import path from 'node:path';
import { createInterface } from 'node:readline/promises';
import { fileURLToPath } from 'node:url';
import {
  RESTORE_USAGE,
  confirmationAccepted,
  describeRestore,
  parseArgs,
  resolveTarget,
  restoreDockerArgs,
} from './postgres-target.mjs';

const apiRoot = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
);

// Mismas variables que el panel `pnpm dev`: las de fit_track_api/.env, sin
// pisar las que ya vengan del shell.
const envFile = path.join(apiRoot, '.env');
if (existsSync(envFile)) process.loadEnvFile(envFile);

const options = parseArgs(process.argv.slice(2));

if (options.help) {
  console.log(RESTORE_USAGE);
  process.exit(0);
}
if (options.errors.length > 0 || !options.dump) {
  for (const error of options.errors) console.error(error);
  console.error(RESTORE_USAGE);
  process.exit(1);
}

const dumpPath = path.isAbsolute(options.dump)
  ? options.dump
  : path.resolve(process.cwd(), options.dump);

if (!existsSync(dumpPath) || !statSync(dumpPath).isFile()) {
  console.error(`No existe el dump: ${dumpPath}`);
  process.exit(1);
}

const target = resolveTarget(options, process.env);
console.log(describeRestore(target, dumpPath).join('\n'));
console.log('');

if (!options.yes) {
  const interactive = Boolean(process.stdin.isTTY && process.stdout.isTTY);
  if (!interactive) {
    console.error(
      'No se modificó nada: falta --yes y no hay terminal interactiva para confirmar.\n' +
        `Revisa el destino de arriba y vuelve a ejecutar con --yes, por ejemplo:\n` +
        `  pnpm run db:restore -- ${options.dump} --yes`,
    );
    process.exit(1);
  }
  const prompt = createInterface({
    input: process.stdin,
    output: process.stdout,
  });
  // Ctrl+C o Ctrl+D rechazan la pregunta: se toma como cancelación.
  const answer = await prompt
    .question(
      `Escribe el nombre de la base ("${target.database}") para confirmar: `,
    )
    .catch(() => '');
  prompt.close();
  if (!confirmationAccepted(answer, target.database)) {
    console.error('Cancelado: no se modificó nada.');
    process.exit(1);
  }
}

const result = spawnSync('docker', restoreDockerArgs(target), {
  cwd: apiRoot,
  input: readFileSync(dumpPath),
  encoding: 'buffer',
  maxBuffer: 1024 * 1024 * 512,
});

const stderr = result.stderr?.toString('utf8') ?? '';
if (result.error || result.status !== 0) {
  console.error(stderr || result.error?.message || 'pg_restore falló');
  process.exit(result.status ?? 1);
}

if (stderr.trim()) {
  console.warn(stderr.trim());
}
console.log(`Restauración aplicada en "${target.database}" desde: ${dumpPath}`);
