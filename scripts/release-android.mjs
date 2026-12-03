#!/usr/bin/env node
// Build de release de Android de FitTrack360 (REL-01, #343).
//
// 1. Construye el AAB y el APK release firmados con la upload key
//    (fit_track_360/android/key.properties, que nunca se versiona).
// 2. Verifica la firma (apksigner y jarsigner) y que no sea la de debug.
// 3. Copia los artefactos fuera del repo, calcula su SHA-256 y escribe SHA256SUMS.
// 4. Regenera docs/distribucion/artefactos.md con versión, commit, hashes y certificado.
//
// Uso (desde la raíz del repo):
//   node scripts/release-android.mjs [--env fit_track_360/env/release.json] [--out <carpeta>] [--no-docs]
import { execFileSync, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  ARTIFACTS_DOC,
  googleWebClientIdFrom,
  isDebugCertificate,
  parseApksigner,
  parseArgs,
  parseBadging,
  parseKeytoolPrintcert,
  parsePubspecVersion,
  renderArtifactsDoc,
  sha256SumsLine,
  validateReleaseEnv,
} from './release-android-lib.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const APP_DIR = path.join(ROOT, 'fit_track_360');
const KEY_PROPERTIES = path.join(APP_DIR, 'android', 'key.properties');
const GOOGLE_SERVICES = path.join(APP_DIR, 'android', 'app', 'google-services.json');

const HELP = `Uso: node scripts/release-android.mjs [opciones]

Construye el AAB y el APK release firmados, verifica la firma, calcula SHA-256
y regenera ${ARTIFACTS_DOC}.

Opciones:
  --env <archivo>   JSON para --dart-define-from-file (por defecto fit_track_360/env/release.json).
                    Debe traer API_BASE_URL con https. Copia fit_track_360/env/release.example.json.
  --out <carpeta>   Dónde dejar los artefactos (por defecto ../fittrack360-release/<versión>/,
                    junto al repo y fuera de él).
  --no-docs         No reescribe ${ARTIFACTS_DOC}.
  -h, --help        Muestra esta ayuda.

Requisitos: fit_track_360/android/key.properties (ver fit_track_360/docs/android-release.md),
Flutter (con mise si está disponible), JDK y Android SDK build-tools (apksigner, aapt2).`;

function fail(message) {
  console.error(`\n[release-android] ${message}`);
  process.exit(1);
}

function step(message) {
  console.log(`\n[release-android] ${message}`);
}

function run(cmd, args, options = {}) {
  return execFileSync(cmd, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], ...options });
}

function tryRun(cmd, args, options = {}) {
  const result = spawnSync(cmd, args, { encoding: 'utf8', ...options });
  return { ok: result.status === 0, out: `${result.stdout ?? ''}${result.stderr ?? ''}` };
}

function hasCommand(cmd) {
  return spawnSync('sh', ['-c', `command -v ${cmd}`], { stdio: 'ignore' }).status === 0;
}

/** `mise exec -- flutter` si el repo usa mise (mise.toml fija la versión); si no, `flutter`. */
function flutterCommand() {
  if (hasCommand('mise')) return { cmd: 'mise', prefix: ['exec', '--', 'flutter'] };
  if (hasCommand('flutter')) return { cmd: 'flutter', prefix: [] };
  fail('No se encontró Flutter ni mise en el PATH.');
}

function androidBuildTools() {
  const sdk =
    process.env.ANDROID_HOME ||
    process.env.ANDROID_SDK_ROOT ||
    path.join(os.homedir(), 'Library', 'Android', 'sdk');
  const dir = path.join(sdk, 'build-tools');
  if (!fs.existsSync(dir)) fail(`No se encontró el Android SDK en ${sdk} (define ANDROID_HOME).`);
  const versions = fs
    .readdirSync(dir)
    .filter((v) => fs.existsSync(path.join(dir, v, 'apksigner')))
    .sort((a, b) => a.localeCompare(b, 'en', { numeric: true }));
  if (versions.length === 0) fail(`No hay build-tools con apksigner en ${dir}.`);
  const tools = path.join(dir, versions[versions.length - 1]);
  return { apksigner: path.join(tools, 'apksigner'), aapt2: path.join(tools, 'aapt2') };
}

function isTracked(file) {
  return tryRun('git', ['ls-files', '--error-unmatch', path.relative(ROOT, file)], { cwd: ROOT }).ok;
}

function sha256Of(file) {
  return createHash('sha256').update(fs.readFileSync(file)).digest('hex');
}

function gitInfo() {
  const sha = run('git', ['rev-parse', 'HEAD'], { cwd: ROOT }).trim();
  const branch = run('git', ['rev-parse', '--abbrev-ref', 'HEAD'], { cwd: ROOT }).trim();
  const dirty = run('git', ['status', '--porcelain', '--untracked-files=no'], { cwd: ROOT }).trim() !== '';
  return { sha, short: sha.slice(0, 7), branch, dirty };
}

function builtAt() {
  const now = new Date();
  const local = new Intl.DateTimeFormat('es-MX', {
    timeZone: 'America/Mexico_City',
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(now);
  return `${local} (hora del centro de México)`;
}

function main() {
  const options = parseArgs(process.argv.slice(2));
  if (options.help) {
    console.log(HELP);
    return;
  }
  if (options.errors.length) fail(`${options.errors.join('\n')}\n\n${HELP}`);

  // --- Comprobaciones previas -------------------------------------------
  step('Comprobando la configuración…');
  if (!fs.existsSync(KEY_PROPERTIES)) {
    fail(
      'Falta fit_track_360/android/key.properties. Créalo con fit_track_360/docs/android-release.md (nunca lo subas).',
    );
  }
  if (isTracked(KEY_PROPERTIES)) fail('key.properties está versionado en git: sácalo del índice antes de seguir.');

  const version = parsePubspecVersion(fs.readFileSync(path.join(APP_DIR, 'pubspec.yaml'), 'utf8'));
  const envFile = path.resolve(ROOT, options.env);
  if (!fs.existsSync(envFile)) {
    fail(`No existe ${path.relative(ROOT, envFile)}. Copia fit_track_360/env/release.example.json y pon la URL HTTPS del API.`);
  }
  if (isTracked(envFile) && !envFile.endsWith('.example.json')) {
    fail(`${path.relative(ROOT, envFile)} está versionado; los entornos reales no van al repo (S3).`);
  }
  let envJson;
  try {
    envJson = JSON.parse(fs.readFileSync(envFile, 'utf8'));
  } catch (error) {
    fail(`${path.relative(ROOT, envFile)} no es JSON válido: ${error.message}`);
  }
  const env = validateReleaseEnv(envJson);
  if (env.errors.length) fail(env.errors.join('\n'));
  if (env.placeholder) {
    console.warn(
      `[release-android] AVISO: ${env.host} es un marcador o una red local. La build sirve para revisar firma y hashes, no para distribuirse.`,
    );
  }

  const defines = ['--dart-define-from-file', envFile];
  if (!envJson.GOOGLE_WEB_CLIENT_ID) {
    const googleServices = JSON.parse(fs.readFileSync(GOOGLE_SERVICES, 'utf8'));
    const packageName = /applicationId\s*=\s*"([^"]+)"/.exec(
      fs.readFileSync(path.join(APP_DIR, 'android', 'app', 'build.gradle.kts'), 'utf8'),
    )?.[1];
    const clientId = googleWebClientIdFrom(googleServices, packageName);
    if (!clientId) fail(`google-services.json no tiene un client ID web para ${packageName}.`);
    defines.push(`--dart-define=GOOGLE_WEB_CLIENT_ID=${clientId}`);
  }

  const outDir = path.resolve(
    options.out ?? path.join(ROOT, '..', 'fittrack360-release', version.full),
  );
  if (outDir.startsWith(`${ROOT}${path.sep}`)) fail('La carpeta de salida debe estar fuera del repositorio.');
  fs.mkdirSync(outDir, { recursive: true });
  const symbolsDir = path.join(outDir, 'simbolos');
  const commit = gitInfo();
  if (commit.dirty) console.warn('[release-android] AVISO: hay cambios sin commitear; la tabla lo indicará.');

  // --- Builds -------------------------------------------------------------
  const flutter = flutterCommand();
  const common = ['--release', '--obfuscate', `--split-debug-info=${symbolsDir}`, ...defines];
  for (const target of ['appbundle', 'apk']) {
    step(`flutter build ${target} ${version.full}…`);
    const result = spawnSync(flutter.cmd, [...flutter.prefix, 'build', target, ...common], {
      cwd: APP_DIR,
      stdio: 'inherit',
    });
    if (result.status !== 0) fail(`flutter build ${target} falló.`);
  }

  // --- Copia a la carpeta de salida ----------------------------------------
  const base = `fittrack360-${version.full}`;
  const aab = path.join(outDir, `${base}.aab`);
  const apk = path.join(outDir, `${base}.apk`);
  fs.copyFileSync(path.join(APP_DIR, 'build/app/outputs/bundle/release/app-release.aab'), aab);
  fs.copyFileSync(path.join(APP_DIR, 'build/app/outputs/flutter-apk/app-release.apk'), apk);
  const mapping = path.join(APP_DIR, 'build/app/outputs/mapping/release/mapping.txt');
  if (fs.existsSync(mapping)) fs.copyFileSync(mapping, path.join(outDir, 'mapping.txt'));

  // --- Verificación de firma ------------------------------------------------
  step('Verificando la firma…');
  const tools = androidBuildTools();
  const apkCheck = tryRun(tools.apksigner, ['verify', '--verbose', '--print-certs', apk]);
  const certificate = parseApksigner(apkCheck.out);
  if (!apkCheck.ok || !certificate.verified) fail(`apksigner no verificó el APK:\n${apkCheck.out}`);
  if (!certificate.schemes.v2 && !certificate.schemes.v3) fail('El APK no tiene firma v2 ni v3.');
  if (isDebugCertificate(certificate.dn)) fail('El APK está firmado con la clave de debug.');

  const aabCheck = tryRun('jarsigner', ['-verify', aab]);
  if (!aabCheck.ok || !/jar verified/i.test(aabCheck.out)) fail(`jarsigner no verificó el AAB:\n${aabCheck.out}`);
  const aabCert = parseKeytoolPrintcert(run('keytool', ['-printcert', '-jarfile', aab]));
  if (aabCert.sha256 !== certificate.sha256) fail('El AAB y el APK no están firmados con el mismo certificado.');

  const badging = parseBadging(run(tools.aapt2, ['dump', 'badging', apk]));
  if (badging.versionName !== version.name || badging.versionCode !== version.build) {
    fail(
      `El APK dice ${badging.versionName}+${badging.versionCode} y pubspec.yaml ${version.full}.`,
    );
  }

  // --- Hashes -----------------------------------------------------------------
  step('Calculando SHA-256…');
  const artifacts = [
    { kind: 'AAB (Google Play)', file: aab },
    { kind: 'APK universal (instalación directa)', file: apk },
  ].map((a) => ({
    ...a,
    fileName: path.basename(a.file),
    bytes: fs.statSync(a.file).size,
    sha256: sha256Of(a.file),
  }));
  fs.writeFileSync(
    path.join(outDir, 'SHA256SUMS'),
    `${artifacts.map((a) => sha256SumsLine(a.sha256, a.fileName)).join('\n')}\n`,
  );

  const flutterVersion = JSON.parse(
    run(flutter.cmd, [...flutter.prefix, '--version', '--machine'], { cwd: APP_DIR }),
  );
  const info = {
    version,
    badging,
    commit,
    builtAt: builtAt(),
    toolchain: { flutter: flutterVersion.frameworkVersion, dart: flutterVersion.dartSdkVersion },
    env,
    artifacts,
    certificate,
    outDirLabel: options.out ? outDir : `../fittrack360-release/${version.full}/`,
  };

  if (options.docs) {
    const doc = path.join(ROOT, ARTIFACTS_DOC);
    fs.mkdirSync(path.dirname(doc), { recursive: true });
    fs.writeFileSync(doc, renderArtifactsDoc(info));
    step(`Tabla actualizada: ${ARTIFACTS_DOC}`);
  }

  step(`Listo. Artefactos en ${outDir}`);
  for (const a of artifacts) console.log(`  ${a.sha256}  ${a.fileName}`);
  console.log(`  Certificado SHA-256: ${certificate.sha256}`);
  console.log(`  Commit: ${commit.short}${commit.dirty ? ' (con cambios sin commitear)' : ''}`);
}

main();
