import assert from 'node:assert/strict';
import { describe, it } from 'node:test';

import {
  DEFAULTS,
  apiEnv,
  containerName,
  databaseUrl,
  flutterTestArgs,
  parseIntegrationArgs,
  postgresRunArgs,
} from '../test-integration.mjs';

describe('parseIntegrationArgs (pnpm test:integration)', () => {
  it('lee --device e ignora el -- de pnpm', () => {
    assert.deepEqual(parseIntegrationArgs(['--', '--device', 'SIM-1']), {
      device: 'SIM-1',
      dbPort: DEFAULTS.dbPort,
      apiPort: DEFAULTS.apiPort,
      apiHost: 'localhost',
      target: 'integration_test',
    });
  });

  it('acepta el emulador de Android con --api-host y puertos propios', () => {
    const options = parseIntegrationArgs([
      '-d',
      'emulator-5554',
      '--api-host',
      '10.0.2.2',
      '--api-port',
      '3020',
      '--db-port',
      '5470',
    ]);
    assert.equal(options.apiHost, '10.0.2.2');
    assert.equal(options.apiPort, 3020);
    assert.equal(options.dbPort, 5470);
  });

  it('toma el dispositivo y los puertos de IT_* si no hay argumentos', () => {
    const options = parseIntegrationArgs([], {
      IT_DEVICE: 'SIM-2',
      IT_API_PORT: '3021',
      IT_DB_PORT: '5471',
    });
    assert.equal(options.device, 'SIM-2');
    assert.equal(options.apiPort, 3021);
    assert.equal(options.dbPort, 5471);
  });

  it('exige el dispositivo', () => {
    assert.throws(() => parseIntegrationArgs([]), /Falta --device/);
  });

  it('no usa los puertos del panel pnpm dev', () => {
    assert.throws(
      () => parseIntegrationArgs(['-d', 'x', '--api-port', '3000']),
      /panel pnpm dev/,
    );
    assert.throws(
      () => parseIntegrationArgs(['-d', 'x', '--db-port', '5432']),
      /panel pnpm dev/,
    );
  });

  it('rechaza opciones desconocidas, valores faltantes y puertos iguales', () => {
    assert.throws(() => parseIntegrationArgs(['-d', 'x', '--foo']), /desconocida/);
    assert.throws(() => parseIntegrationArgs(['--device']), /necesita un valor/);
    assert.throws(
      () => parseIntegrationArgs(['-d', 'x', '--api-port', '5466']),
      /distintos/,
    );
  });
});

describe('comandos de la prueba de integración', () => {
  it('el Postgres temporal solo escucha en loopback y se borra al parar', () => {
    const args = postgresRunArgs(containerName(42), 5466);
    assert.ok(args.includes('--rm'));
    assert.ok(args.includes('127.0.0.1:5466:5432'));
    assert.ok(args.includes('ft360-it-postgres-42'));
  });

  it('el API corre con auth mock, sin push y contra la base temporal', () => {
    const env = apiEnv(
      { PATH: '/bin', FIREBASE_AUTH_MODE: 'admin' },
      { dbPort: 5466, apiPort: 3016, uploadDir: '/tmp/u' },
    );
    assert.equal(env.PATH, '/bin');
    assert.equal(env.FIREBASE_AUTH_MODE, 'mock');
    assert.equal(env.FIREBASE_MESSAGING_MODE, 'disabled');
    assert.equal(env.NODE_ENV, 'test');
    assert.equal(env.PORT, '3016');
    assert.equal(env.DATABASE_URL, databaseUrl(5466));
    assert.match(env.DATABASE_URL, /@127\.0\.0\.1:5466\//);
  });

  it('flutter test apunta el API_BASE_URL al API temporal', () => {
    assert.deepEqual(
      flutterTestArgs({
        device: 'SIM-1',
        apiHost: 'localhost',
        apiPort: 3016,
        target: 'integration_test',
      }),
      [
        'test',
        'integration_test',
        '-d',
        'SIM-1',
        '--dart-define=API_BASE_URL=http://localhost:3016',
      ],
    );
  });
});
