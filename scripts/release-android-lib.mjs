// Funciones puras de scripts/release-android.mjs (REL-01, #343).
// Viven aparte para probarlas sin compilar nada (scripts/__tests__).

// Única fuente de la URL del API para la release: la deja NUBE-01 (#351) y la
// documenta docs/despliegue.md. Está versionada porque la URL es pública.
export const DEFAULT_ENV_FILE = 'fit_track_360/env/prod.json';
/** Claves que puede traer un archivo de entorno versionado (nada secreto). */
export const PUBLIC_ENV_KEYS = ['API_BASE_URL', 'apiBaseUrl'];
export const ARTIFACTS_DOC = 'docs/distribucion/artefactos.md';

/** Hosts que no sirven para una build que se va a distribuir. */
const PLACEHOLDER_HOST =
  /(^|\.)(invalid|example|test|localhost|local)$|^localhost$|^10\.0\.2\.2$|^127\.|^192\.168\.|^10\.|^172\.(1[6-9]|2\d|3[01])\./;

export function parseArgs(argv) {
  const options = { env: DEFAULT_ENV_FILE, out: null, docs: true, help: false, errors: [] };
  const args = argv.filter((arg) => arg !== '--');
  for (let i = 0; i < args.length; i += 1) {
    const arg = args[i];
    if (arg === '-h' || arg === '--help') {
      options.help = true;
    } else if (arg === '--no-docs') {
      options.docs = false;
    } else if (arg === '--env' || arg === '--out') {
      const value = args[i + 1];
      if (value === undefined || value.startsWith('--')) {
        options.errors.push(`${arg} necesita un valor`);
      } else {
        options[arg.slice(2)] = value;
        i += 1;
      }
    } else {
      options.errors.push(`Opción desconocida: ${arg}`);
    }
  }
  return options;
}

/**
 * Un archivo de entorno versionado solo puede traer claves públicas (S3): si
 * trae otra, se devuelve el error; si no, null.
 */
export function trackedEnvProblem(env) {
  const extra = Object.keys(env ?? {}).filter((key) => !PUBLIC_ENV_KEYS.includes(key));
  return extra.length
    ? `El archivo de entorno está versionado y trae claves que no son públicas (${extra.join(', ')}); muévelas a un archivo sin versionar o a --dart-define.`
    : null;
}

/** Lee `version: X.Y.Z+N` de pubspec.yaml. */
export function parsePubspecVersion(pubspec) {
  const match = /^version:\s*['"]?([^\s'"]+)['"]?\s*$/m.exec(pubspec);
  if (!match) throw new Error('pubspec.yaml no tiene la clave version.');
  const full = match[1];
  const parts = /^(\d+)\.(\d+)\.(\d+)\+(\d+)$/.exec(full);
  if (!parts) {
    throw new Error(`La versión «${full}» no sigue SemVer + build (X.Y.Z+N).`);
  }
  const build = Number(parts[4]);
  if (build < 1 || build > 2100000000) {
    throw new Error(`El build ${build} no es un versionCode válido de Android (1 a 2100000000).`);
  }
  return { full, name: `${parts[1]}.${parts[2]}.${parts[3]}`, build };
}

/**
 * Valida el JSON de --dart-define-from-file. La release no permite texto
 * plano (S2), así que API_BASE_URL tiene que ser https.
 */
export function validateReleaseEnv(env) {
  const errors = [];
  if (env === null || typeof env !== 'object' || Array.isArray(env)) {
    return { errors: ['El archivo de entorno debe ser un objeto JSON.'], apiBaseUrl: null };
  }
  const apiBaseUrl = env.API_BASE_URL;
  let host = null;
  if (typeof apiBaseUrl !== 'string' || apiBaseUrl.trim() === '') {
    errors.push('Falta API_BASE_URL en el archivo de entorno.');
  } else {
    let url = null;
    try {
      url = new URL(apiBaseUrl);
    } catch {
      errors.push(`API_BASE_URL no es una URL válida: ${apiBaseUrl}`);
    }
    if (url) {
      host = url.hostname;
      if (url.protocol !== 'https:') {
        errors.push('API_BASE_URL debe usar https: la release no permite tráfico en texto plano (S2).');
      }
      if (url.username || url.password) {
        errors.push('API_BASE_URL no debe llevar usuario ni contraseña.');
      }
    }
  }
  const placeholder = host !== null && PLACEHOLDER_HOST.test(host);
  return { errors, apiBaseUrl: errors.length ? null : apiBaseUrl.replace(/\/+$/, ''), host, placeholder };
}

/** Client ID web (client_type 3) del google-services.json para el paquete. */
export function googleWebClientIdFrom(googleServices, packageName) {
  const clients = Array.isArray(googleServices?.client) ? googleServices.client : [];
  const client = clients.find(
    (c) => c?.client_info?.android_client_info?.package_name === packageName,
  );
  const web = (client?.oauth_client ?? []).find((o) => o?.client_type === 3);
  return typeof web?.client_id === 'string' ? web.client_id : null;
}

/** Normaliza una huella (con o sin `:`) a hex en minúsculas. */
export function normalizeFingerprint(value) {
  return String(value ?? '')
    .replace(/[^0-9a-fA-F]/g, '')
    .toLowerCase();
}

/** Formato de consola de Play: AA:BB:CC… */
export function colonFingerprint(value) {
  const hex = normalizeFingerprint(value).toUpperCase();
  return hex.match(/.{2}/g)?.join(':') ?? '';
}

/** Salida de `apksigner verify --verbose --print-certs`. */
export function parseApksigner(output) {
  const field = (label) => {
    const match = new RegExp(`^Signer #1 certificate ${label}:\\s*(.+)$`, 'm').exec(output);
    return match ? match[1].trim() : null;
  };
  const scheme = (n) => {
    const match = new RegExp(`using v${n} scheme[^:]*:\\s*(true|false)`, 'm').exec(output);
    return match ? match[1] === 'true' : false;
  };
  return {
    verified: /^Verifies$/m.test(output),
    dn: field('DN'),
    sha256: normalizeFingerprint(field('SHA-256 digest')),
    sha1: normalizeFingerprint(field('SHA-1 digest')),
    schemes: { v1: scheme(1), v2: scheme(2), v3: scheme(3) },
  };
}

/** Salida de `keytool -printcert -jarfile app.aab`. */
export function parseKeytoolPrintcert(output) {
  const owner = /^(?:Owner|Propietario):\s*(.+)$/m.exec(output);
  const sha256 = /SHA256:\s*([0-9A-Fa-f:]+)/.exec(output);
  return {
    owner: owner ? owner[1].trim() : null,
    sha256: sha256 ? normalizeFingerprint(sha256[1]) : '',
  };
}

/** Salida de `aapt2 dump badging app.apk`. */
export function parseBadging(output) {
  const pkg = /^package: name='([^']+)' versionCode='(\d+)' versionName='([^']*)'/m.exec(output);
  const sdk = /^(?:minSdkVersion|sdkVersion):'(\d+)'/m.exec(output);
  const target = /^targetSdkVersion:'(\d+)'/m.exec(output);
  const permissions = [...output.matchAll(/^uses-permission: name='([^']+)'/gm)].map((m) => m[1]);
  return {
    packageName: pkg ? pkg[1] : null,
    versionCode: pkg ? Number(pkg[2]) : null,
    versionName: pkg ? pkg[3] : null,
    minSdk: sdk ? Number(sdk[1]) : null,
    targetSdk: target ? Number(target[1]) : null,
    permissions: [...new Set(permissions)].sort(),
  };
}

/** Google Play rechaza paquetes `com.example.*` al subir el AAB. */
export function playRejectsPackage(packageName) {
  return /^com\.example(\.|$)/.test(packageName ?? '');
}

export function isDebugCertificate(dn) {
  return /CN=Android Debug/i.test(dn ?? '');
}

/** Línea de un archivo SHA256SUMS compatible con `shasum -a 256 -c`. */
export function sha256SumsLine(hash, fileName) {
  return `${hash}  ${fileName}`;
}

function formatBytes(bytes) {
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB (${bytes.toLocaleString('en-US')} bytes)`;
}

/** Documento docs/distribucion/artefactos.md, regenerado en cada corrida. */
export function renderArtifactsDoc(info) {
  const dirty = info.commit.dirty ? ' (con cambios sin commitear: no es reproducible)' : '';
  const apiLine = info.env.placeholder
    ? `\`${info.env.apiBaseUrl}\` · **marcador de prueba, no apto para distribuir**: el destino en la nube aún no está decidido (ver \`docs/estado.md\`). Antes de entregar, vuelve a correr el script con la URL HTTPS real.`
    : `\`${info.env.apiBaseUrl}\``;
  const rows = info.artifacts
    .map(
      (a) =>
        `| ${a.kind} | \`${a.fileName}\` | ${formatBytes(a.bytes)} | \`${a.sha256}\` |`,
    )
    .join('\n');
  const permissions = info.badging.permissions.length
    ? info.badging.permissions.map((p) => `- \`${p}\``).join('\n')
    : '- (ninguno)';
  return `# Artefactos de release — FitTrack360 ${info.version.full}

> **Archivo generado** por \`node scripts/release-android.mjs\` (REL-01, #343). No lo edites a mano: vuelve a correr el script. Cómo se usa: [README.md](README.md#cómo-se-generan-los-artefactos).

## Build

| Campo | Valor |
| --- | --- |
| Versión (SemVer + build) | \`${info.version.full}\` |
| \`versionName\` / \`versionCode\` (APK) | \`${info.badging.versionName}\` / \`${info.badging.versionCode}\` |
| Paquete (\`applicationId\`) | \`${info.badging.packageName}\`${playRejectsPackage(info.badging.packageName) ? ' · Google Play no acepta paquetes `com.example`: cambiarlo antes de subir el AAB (ver [privada.md](privada.md#1-antes-de-la-primera-subida))' : ''} |
| \`minSdk\` / \`targetSdk\` | ${info.badging.minSdk} / ${info.badging.targetSdk} |
| Commit | \`${info.commit.sha}\` (rama \`${info.commit.branch}\`)${dirty} |
| Fecha de la build | ${info.builtAt} |
| Flutter / Dart | ${info.toolchain.flutter} / ${info.toolchain.dart} |
| \`API_BASE_URL\` | ${apiLine} |
| Ofuscación | \`--obfuscate --split-debug-info\` (símbolos en \`simbolos/\` junto a los artefactos, fuera del repo) |
| Carpeta de salida | \`${info.outDirLabel}\` (fuera del repo) |

## Artefactos y SHA-256

| Artefacto | Archivo | Tamaño | SHA-256 |
| --- | --- | --- | --- |
${rows}

Comprobar un archivo descargado (debe imprimir el mismo hash):

\`\`\`bash
shasum -a 256 ${info.artifacts[1]?.fileName ?? info.artifacts[0].fileName}
# o, en la carpeta de salida:
shasum -a 256 -c SHA256SUMS
\`\`\`

## Certificado de firma (upload key)

| Campo | Valor |
| --- | --- |
| Titular (DN) | \`${info.certificate.dn}\` |
| SHA-256 | \`${colonFingerprint(info.certificate.sha256)}\` |
| SHA-1 | \`${colonFingerprint(info.certificate.sha1)}\` |
| Esquemas del APK (\`apksigner\`) | v1: ${info.certificate.schemes.v1 ? 'sí' : 'no'} · v2: ${info.certificate.schemes.v2 ? 'sí' : 'no'} · v3: ${info.certificate.schemes.v3 ? 'sí' : 'no'} |
| AAB (\`jarsigner -verify\` + \`keytool -printcert\`) | Verificado; mismo certificado que el APK |

Las huellas son públicas (van dentro de cada APK). Sirven para registrar la app en Firebase (Google Sign-In) y para comprobar que una instalación viene de este equipo. El keystore y sus contraseñas **no** están en el repositorio.

## Permisos del manifiesto fusionado (APK release)

Leídos del APK con \`aapt2 dump badging\`; deben coincidir con \`docs/permisos.md\` y con [seguridad-datos.md](seguridad-datos.md).

${permissions}
`;
}
