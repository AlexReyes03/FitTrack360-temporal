import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';

import {
  DEFAULT_ENV_FILE,
  colonFingerprint,
  googleWebClientIdFrom,
  isDebugCertificate,
  normalizeFingerprint,
  parseApksigner,
  parseArgs,
  parseBadging,
  parseKeytoolPrintcert,
  parsePubspecVersion,
  playRejectsPackage,
  renderArtifactsDoc,
  sha256SumsLine,
  trackedEnvProblem,
  validateReleaseEnv,
} from '../release-android-lib.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');

describe('parseArgs (release:android)', () => {
  it('usa el entorno de release por defecto y escribe la tabla', () => {
    const options = parseArgs([]);
    assert.equal(options.env, DEFAULT_ENV_FILE);
    assert.equal(options.out, null);
    assert.equal(options.docs, true);
    assert.deepEqual(options.errors, []);
  });

  it('lee --env, --out y --no-docs, ignorando el -- de pnpm', () => {
    const options = parseArgs(['--', '--env', 'otro.json', '--out', '/tmp/x', '--no-docs']);
    assert.equal(options.env, 'otro.json');
    assert.equal(options.out, '/tmp/x');
    assert.equal(options.docs, false);
  });

  it('reporta opciones desconocidas y valores faltantes', () => {
    assert.deepEqual(parseArgs(['--force']).errors, ['Opción desconocida: --force']);
    assert.deepEqual(parseArgs(['--env']).errors, ['--env necesita un valor']);
    assert.deepEqual(parseArgs(['--out', '--no-docs']).errors, ['--out necesita un valor']);
  });
});

describe('parsePubspecVersion', () => {
  it('separa versionName y versionCode', () => {
    assert.deepEqual(parsePubspecVersion('name: x\nversion: 1.0.0+2\n'), {
      full: '1.0.0+2',
      name: '1.0.0',
      build: 2,
    });
  });

  it('rechaza versiones sin build o fuera de SemVer', () => {
    assert.throws(() => parsePubspecVersion('version: 1.0.0\n'), /SemVer \+ build/);
    assert.throws(() => parsePubspecVersion('version: 1.0+3\n'), /SemVer \+ build/);
    assert.throws(() => parsePubspecVersion('name: x\n'), /no tiene la clave version/);
  });

  it('rechaza un versionCode que Android no acepta', () => {
    assert.throws(() => parsePubspecVersion('version: 1.0.0+0\n'), /versionCode/);
    assert.throws(() => parsePubspecVersion('version: 1.0.0+2100000001\n'), /versionCode/);
  });
});

describe('entorno de la release (una sola fuente de la URL)', () => {
  it('por defecto usa fit_track_360/env/prod.json, el de NUBE-01', () => {
    assert.equal(DEFAULT_ENV_FILE, 'fit_track_360/env/prod.json');
  });

  it('env/prod.json existe, es https, no es un marcador y solo trae claves públicas', () => {
    const env = JSON.parse(fs.readFileSync(path.join(ROOT, DEFAULT_ENV_FILE), 'utf8'));
    const result = validateReleaseEnv(env);
    assert.deepEqual(result.errors, []);
    assert.equal(result.placeholder, false);
    assert.equal(trackedEnvProblem(env), null);
  });

  it('no se versiona un env/release*.json paralelo', () => {
    const gitignore = fs.readFileSync(path.join(ROOT, 'fit_track_360', '.gitignore'), 'utf8');
    assert.doesNotMatch(gitignore, /^!env\/release/m);
  });

  it('rechaza claves no públicas en un entorno versionado', () => {
    assert.match(
      trackedEnvProblem({ API_BASE_URL: 'https://x.mx', USDA_API_KEY: 'abc' }),
      /USDA_API_KEY/,
    );
    assert.equal(trackedEnvProblem({ API_BASE_URL: 'https://x.mx', apiBaseUrl: 'https://x.mx' }), null);
  });
});

describe('validateReleaseEnv', () => {
  it('acepta una URL https y quita la barra final', () => {
    const env = validateReleaseEnv({ API_BASE_URL: 'https://api.fittrack360.mx/' });
    assert.deepEqual(env.errors, []);
    assert.equal(env.apiBaseUrl, 'https://api.fittrack360.mx');
    assert.equal(env.placeholder, false);
  });

  it('rechaza http porque la release no permite texto plano (S2)', () => {
    const env = validateReleaseEnv({ API_BASE_URL: 'http://10.0.2.2:3000' });
    assert.match(env.errors[0], /https/);
    assert.equal(env.apiBaseUrl, null);
  });

  it('rechaza la falta de URL, URLs inválidas y credenciales en la URL', () => {
    assert.match(validateReleaseEnv({}).errors[0], /Falta API_BASE_URL/);
    assert.match(validateReleaseEnv({ API_BASE_URL: 'no es url' }).errors[0], /no es una URL/);
    assert.match(
      validateReleaseEnv({ API_BASE_URL: 'https://u:p@api.fittrack360.mx' }).errors[0],
      /usuario ni contraseña/,
    );
    assert.match(validateReleaseEnv([]).errors[0], /objeto JSON/);
  });

  it('marca como marcador los dominios reservados y las redes locales', () => {
    for (const url of [
      'https://api.fittrack360.invalid',
      'https://demo.example',
      'https://localhost:3000',
      'https://192.168.1.20:3000',
    ]) {
      assert.equal(validateReleaseEnv({ API_BASE_URL: url }).placeholder, true, url);
    }
  });
});

describe('googleWebClientIdFrom', () => {
  const services = {
    client: [
      {
        client_info: { android_client_info: { package_name: 'com.example.fit_track_360' } },
        oauth_client: [
          { client_id: 'android-id', client_type: 1 },
          { client_id: 'web-id', client_type: 3 },
        ],
      },
    ],
  };

  it('devuelve el client ID web (tipo 3) del paquete', () => {
    assert.equal(googleWebClientIdFrom(services, 'com.example.fit_track_360'), 'web-id');
  });

  it('devuelve null si el paquete no está registrado', () => {
    assert.equal(googleWebClientIdFrom(services, 'mx.edu.utez.fittrack360'), null);
    assert.equal(googleWebClientIdFrom({}, 'x'), null);
  });
});

describe('verificación de firma', () => {
  const apksigner = `Verifies
Verified using v1 scheme (JAR signing): false
Verified using v2 scheme (APK Signature Scheme v2): true
Verified using v3 scheme (APK Signature Scheme v3): true
Verified using v3.1 scheme (APK Signature Scheme v3.1): false
Verified using v4 scheme (APK Signature Scheme v4): false
Number of signers: 1
Signer #1 certificate DN: CN=FitTrack360, OU=Equipo, O=UTEZ, L=Emiliano Zapata, ST=Morelos, C=MX
Signer #1 certificate SHA-256 digest: 0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f9
Signer #1 certificate SHA-1 digest: 00112233445566778899aabbccddeeff00112233
Signer #1 certificate MD5 digest: 00112233445566778899aabbccddeeff
`;

  it('lee DN, huellas y esquemas de apksigner', () => {
    const cert = parseApksigner(apksigner);
    assert.equal(cert.verified, true);
    assert.match(cert.dn, /^CN=FitTrack360/);
    assert.equal(cert.sha1, '00112233445566778899aabbccddeeff00112233');
    assert.deepEqual(cert.schemes, { v1: false, v2: true, v3: true });
  });

  it('no da por verificado un APK sin la línea Verifies', () => {
    assert.equal(parseApksigner('DOES NOT VERIFY\nERROR: …').verified, false);
  });

  it('lee la huella SHA-256 de keytool y la compara normalizada', () => {
    const keytool = `Signer #1:

Certificate #1:
Owner: CN=FitTrack360, OU=Equipo, O=UTEZ
Certificate fingerprints:
\t SHA1: 00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33
\t SHA256: 0A:1B:2C:3D:4E:5F:60:71:82:93:A4:B5:C6:D7:E8:F9:0A:1B:2C:3D:4E:5F:60:71:82:93:A4:B5:C6:D7:E8:F9
`;
    const aab = parseKeytoolPrintcert(keytool);
    assert.equal(aab.owner, 'CN=FitTrack360, OU=Equipo, O=UTEZ');
    assert.equal(aab.sha256, parseApksigner(apksigner).sha256);
  });

  it('detecta la clave de debug', () => {
    assert.equal(isDebugCertificate('C=US, O=Android, CN=Android Debug'), true);
    assert.equal(isDebugCertificate('CN=FitTrack360'), false);
  });

  it('formatea huellas como las muestra Play Console', () => {
    assert.equal(normalizeFingerprint('AA:bb:0C'), 'aabb0c');
    assert.equal(colonFingerprint('aabb0c'), 'AA:BB:0C');
  });
});

describe('parseBadging', () => {
  it('lee paquete, versiones, SDK y permisos sin duplicados', () => {
    const badging = parseBadging(`package: name='com.example.fit_track_360' versionCode='2' versionName='1.0.0' platformBuildVersionName='16'
minSdkVersion:'24'
targetSdkVersion:'36'
uses-permission: name='android.permission.INTERNET'
uses-permission: name='android.permission.POST_NOTIFICATIONS'
uses-permission: name='android.permission.INTERNET'
application-label:'FitTrack360'
`);
    assert.equal(badging.packageName, 'com.example.fit_track_360');
    assert.equal(badging.versionCode, 2);
    assert.equal(badging.versionName, '1.0.0');
    assert.equal(badging.minSdk, 24);
    assert.equal(badging.targetSdk, 36);
    assert.deepEqual(badging.permissions, [
      'android.permission.INTERNET',
      'android.permission.POST_NOTIFICATIONS',
    ]);
  });

  it('avisa que Play rechaza com.example', () => {
    assert.equal(playRejectsPackage('com.example.fit_track_360'), true);
    assert.equal(playRejectsPackage('mx.edu.utez.fittrack360'), false);
  });
});

describe('renderArtifactsDoc', () => {
  const info = {
    version: { full: '1.0.0+2', name: '1.0.0', build: 2 },
    badging: {
      packageName: 'com.example.fit_track_360',
      versionCode: 2,
      versionName: '1.0.0',
      minSdk: 24,
      targetSdk: 36,
      permissions: ['android.permission.INTERNET'],
    },
    commit: { sha: 'abc1234def', short: 'abc1234', branch: 'main', dirty: false },
    builtAt: '3 dic 2026, 15:00',
    toolchain: { flutter: '3.47.7', dart: '3.13.3' },
    env: { apiBaseUrl: 'https://api.fittrack360.invalid', placeholder: true },
    artifacts: [
      { kind: 'AAB', fileName: 'fittrack360-1.0.0+2.aab', bytes: 1048576, sha256: 'a'.repeat(64) },
      { kind: 'APK', fileName: 'fittrack360-1.0.0+2.apk', bytes: 2097152, sha256: 'b'.repeat(64) },
    ],
    certificate: {
      dn: 'CN=FitTrack360',
      sha256: 'ab'.repeat(32),
      sha1: 'cd'.repeat(20),
      schemes: { v1: false, v2: true, v3: true },
    },
    outDirLabel: '../fittrack360-release/1.0.0+2/',
  };

  it('incluye versión, commit, hashes, certificado y permisos', () => {
    const doc = renderArtifactsDoc(info);
    assert.match(doc, /^# Artefactos de release — FitTrack360 1\.0\.0\+2/);
    assert.match(doc, /`abc1234def` \(rama `main`\)/);
    assert.match(doc, new RegExp(`\`${'a'.repeat(64)}\``));
    assert.match(doc, /1\.0 MB \(1,048,576 bytes\)/);
    assert.match(doc, /AB:AB:AB/);
    assert.match(doc, /- `android\.permission\.INTERNET`/);
    assert.match(doc, /no apto para distribuir/);
    assert.match(doc, /no acepta paquetes `com\.example`/);
    assert.doesNotMatch(doc, /sin commitear/);
  });

  it('marca una build hecha con cambios sin commitear', () => {
    const doc = renderArtifactsDoc({ ...info, commit: { ...info.commit, dirty: true } });
    assert.match(doc, /con cambios sin commitear/);
  });

  it('escribe SHA256SUMS en el formato de shasum -c', () => {
    assert.equal(sha256SumsLine('f'.repeat(64), 'a.apk'), `${'f'.repeat(64)}  a.apk`);
  });
});
