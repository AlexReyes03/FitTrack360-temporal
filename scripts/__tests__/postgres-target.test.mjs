import assert from 'node:assert/strict';
import { describe, it } from 'node:test';

import {
  backupDockerArgs,
  confirmationAccepted,
  describeRestore,
  parseArgs,
  redactDatabaseUrl,
  resolveTarget,
  restoreDockerArgs,
} from '../../fit_track_api/scripts/postgres-target.mjs';
import { PG_CONTAINER, postgresCredentials } from '../dev-menu-docker.mjs';

describe('parseArgs (db:restore / db:backup)', () => {
  it('lee el dump y --yes, ignorando el -- de pnpm', () => {
    const options = parseArgs(['--', 'backups/a.dump', '--yes']);
    assert.equal(options.dump, 'backups/a.dump');
    assert.equal(options.yes, true);
    assert.deepEqual(options.errors, []);
  });

  it('sin --yes no confirma', () => {
    assert.equal(parseArgs(['a.dump']).yes, false);
    assert.equal(parseArgs(['a.dump', '-y']).yes, true);
  });

  it('lee --container, --compose y --db', () => {
    assert.equal(parseArgs(['a.dump', '--container', 'otro-pg']).container, 'otro-pg');
    assert.equal(parseArgs(['a.dump', '--compose']).compose, true);
    assert.equal(parseArgs(['a.dump', '--db', 'qa']).db, 'qa');
  });

  it('reporta opciones desconocidas, valores faltantes y argumentos de más', () => {
    assert.deepEqual(parseArgs(['a.dump', '--force']).errors, ['Opción desconocida: --force']);
    assert.deepEqual(parseArgs(['a.dump', '--db']).errors, ['--db necesita un valor']);
    assert.deepEqual(parseArgs(['a.dump', '--db', '--yes']).errors, ['--db necesita un valor']);
    assert.equal(parseArgs(['a.dump', '--db', '--yes']).yes, true);
    assert.deepEqual(parseArgs(['a.dump', 'b.dump']).errors, ['Argumento de más: b.dump']);
    assert.deepEqual(parseArgs(['a.dump', '--compose', '--container', 'x']).errors, [
      'Usa --compose o --container, no ambos',
    ]);
  });
});

describe('resolveTarget', () => {
  it('sin variables usa la misma base, usuario y contenedor que el panel pnpm dev', () => {
    const target = resolveTarget({}, {});
    const panel = postgresCredentials(undefined);
    assert.equal(target.database, panel.database);
    assert.equal(target.database, 'fittrack');
    assert.equal(target.user, panel.user);
    assert.deepEqual(target.server, { kind: 'container', name: PG_CONTAINER });
    assert.equal(target.databaseSource, 'valor por defecto del panel pnpm dev');
  });

  it('toma base y usuario de DATABASE_URL, como el panel', () => {
    const env = { DATABASE_URL: 'postgresql://ana:secreta@localhost:5432/fittrack_db' };
    const target = resolveTarget({}, env);
    assert.equal(target.database, postgresCredentials(env.DATABASE_URL).database);
    assert.equal(target.database, 'fittrack_db');
    assert.equal(target.user, 'ana');
    assert.equal(target.databaseSource, 'DATABASE_URL');
  });

  it('respeta la prioridad --db > POSTGRES_DB > DATABASE_URL', () => {
    const env = {
      DATABASE_URL: 'postgresql://ana:secreta@localhost:5432/desde_url',
      POSTGRES_DB: 'desde_env',
      POSTGRES_USER: 'beto',
    };
    assert.equal(resolveTarget({}, env).database, 'desde_env');
    assert.equal(resolveTarget({}, env).user, 'beto');
    const flagged = resolveTarget({ db: 'desde_flag' }, env);
    assert.equal(flagged.database, 'desde_flag');
    assert.equal(flagged.databaseSource, '--db');
  });

  it('elige compose o un contenedor explícito', () => {
    assert.deepEqual(resolveTarget({ compose: true }, {}).server, { kind: 'compose', name: 'postgres' });
    assert.deepEqual(resolveTarget({ container: 'qa-pg' }, {}).server, { kind: 'container', name: 'qa-pg' });
    assert.deepEqual(resolveTarget({}, { POSTGRES_CONTAINER: 'env-pg' }).server, {
      kind: 'container',
      name: 'env-pg',
    });
  });

  it('marca un DATABASE_URL remoto', () => {
    assert.equal(
      resolveTarget({}, { DATABASE_URL: 'postgresql://u:p@db.example.com:5432/prod' }).databaseUrlIsRemote,
      true,
    );
    assert.equal(resolveTarget({}, { DATABASE_URL: 'postgresql://u:p@127.0.0.1:5432/x' }).databaseUrlIsRemote, false);
  });
});

describe('describeRestore', () => {
  it('muestra servidor, base y acción sin la contraseña', () => {
    const env = { DATABASE_URL: 'postgresql://ana:S3cr3t0@db.example.com:6543/prod?sslmode=require' };
    const text = describeRestore(resolveTarget({}, env), '/tmp/a.dump').join('\n');
    assert.match(text, /contenedor Docker "fittrack-postgres"/);
    assert.match(text, /Base: {5}prod/);
    assert.match(text, /postgresql:\/\/ana@db\.example\.com:6543\/prod/);
    assert.match(text, /pg_restore --clean --if-exists/);
    assert.match(text, /no es local/);
    assert.doesNotMatch(text, /S3cr3t0/);
    assert.doesNotMatch(text, /sslmode/);
  });
});

describe('redactDatabaseUrl', () => {
  it('quita la contraseña y los parámetros', () => {
    assert.equal(
      redactDatabaseUrl('postgresql://fittrack:fittrack@localhost:5432/fittrack'),
      'postgresql://fittrack@localhost:5432/fittrack',
    );
    assert.equal(redactDatabaseUrl(undefined), null);
    assert.equal(redactDatabaseUrl('no-es-url'), '(DATABASE_URL no válida)');
  });
});

describe('argumentos de docker', () => {
  it('restaura en el contenedor del panel con docker exec -i', () => {
    assert.deepEqual(restoreDockerArgs(resolveTarget({}, {})), [
      'exec',
      '-i',
      'fittrack-postgres',
      'pg_restore',
      '-U',
      'fittrack',
      '-d',
      'fittrack',
      '--clean',
      '--if-exists',
      '--no-owner',
      '--no-acl',
    ]);
  });

  it('respalda en el compose con docker compose exec -T', () => {
    assert.deepEqual(backupDockerArgs(resolveTarget({ compose: true, db: 'fittrack_db' }, {})), [
      'compose',
      'exec',
      '-T',
      'postgres',
      'pg_dump',
      '-U',
      'fittrack',
      '-d',
      'fittrack_db',
      '-Fc',
    ]);
  });
});

describe('confirmationAccepted', () => {
  it('solo acepta el nombre exacto de la base', () => {
    assert.equal(confirmationAccepted(' fittrack \n', 'fittrack'), true);
    assert.equal(confirmationAccepted('s', 'fittrack'), false);
    assert.equal(confirmationAccepted('', 'fittrack'), false);
    assert.equal(confirmationAccepted(undefined, 'fittrack'), false);
  });
});
