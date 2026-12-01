import assert from 'node:assert/strict';
import { describe, it } from 'node:test';

import {
  apiRunArgs,
  bindingsForHostPort,
  containerDatabaseUrl,
  exposedBindings,
  inspectBindingsExposed,
  mountsVolume,
  parsePorts,
  postgresCredentials,
  postgresRunArgs,
  resolveApiBindAddress,
} from '../dev-menu-docker.mjs';

function publishedPorts(args) {
  return args.flatMap((arg, index) => (args[index - 1] === '-p' ? [arg] : []));
}

describe('parsePorts', () => {
  it('lee bindings IPv4 e IPv6 de docker ps', () => {
    assert.deepEqual(parsePorts('0.0.0.0:5432->5432/tcp, [::]:5432->5432/tcp'), [
      { hostIp: '0.0.0.0', hostPort: 5432, containerPort: 5432, protocol: 'tcp' },
      { hostIp: '::', hostPort: 5432, containerPort: 5432, protocol: 'tcp' },
    ]);
  });

  it('lee un binding en loopback', () => {
    assert.deepEqual(parsePorts('127.0.0.1:3000->3000/tcp'), [
      { hostIp: '127.0.0.1', hostPort: 3000, containerPort: 3000, protocol: 'tcp' },
    ]);
  });

  it('ignora puertos expuestos sin publicar y columnas vacías', () => {
    assert.deepEqual(parsePorts('5432/tcp'), []);
    assert.deepEqual(parsePorts(''), []);
    assert.deepEqual(parsePorts(undefined), []);
  });
});

describe('bindingsForHostPort / exposedBindings', () => {
  it('no confunde 5441->5432 con el puerto 5432 del host', () => {
    assert.deepEqual(bindingsForHostPort('0.0.0.0:5441->5432/tcp', 5432), []);
  });

  it('marca como expuesto el contenedor viejo publicado en 0.0.0.0 y [::]', () => {
    const exposed = exposedBindings('0.0.0.0:5432->5432/tcp, [::]:5432->5432/tcp', 5432);
    assert.deepEqual(
      exposed.map((binding) => binding.hostIp),
      ['0.0.0.0', '::'],
    );
  });

  it('no marca el binding 127.0.0.1', () => {
    assert.deepEqual(exposedBindings('127.0.0.1:5432->5432/tcp', 5432), []);
  });
});

describe('inspectBindingsExposed', () => {
  it('HostIp vacío equivale a todas las interfaces', () => {
    assert.equal(inspectBindingsExposed({ '5432/tcp': [{ HostIp: '', HostPort: '5432' }] }, 5432), true);
    assert.equal(inspectBindingsExposed({ '5432/tcp': [{ HostIp: '0.0.0.0', HostPort: '5432' }] }, 5432), true);
  });

  it('127.0.0.1 o sin bindings no está expuesto', () => {
    assert.equal(inspectBindingsExposed({ '5432/tcp': [{ HostIp: '127.0.0.1', HostPort: '5432' }] }, 5432), false);
    assert.equal(inspectBindingsExposed({}, 5432), false);
    assert.equal(inspectBindingsExposed(null, 5432), false);
  });
});

describe('mountsVolume', () => {
  it('reconoce el volumen de datos de Postgres', () => {
    const mounts = [{ Type: 'volume', Name: 'fittrack-pgdata', Destination: '/var/lib/postgresql/data' }];
    assert.equal(mountsVolume(mounts, 'fittrack-pgdata'), true);
    assert.equal(mountsVolume(mounts, 'otro'), false);
    assert.equal(mountsVolume([], 'fittrack-pgdata'), false);
  });
});

describe('resolveApiBindAddress', () => {
  it('usa 127.0.0.1 por defecto', () => {
    assert.deepEqual(resolveApiBindAddress(undefined, ''), { address: '127.0.0.1', invalid: null });
  });

  it('respeta API_BIND_ADDRESS=0.0.0.0 y el primer valor definido', () => {
    assert.deepEqual(resolveApiBindAddress('0.0.0.0', '127.0.0.1'), { address: '0.0.0.0', invalid: null });
    assert.deepEqual(resolveApiBindAddress(undefined, ' 0.0.0.0 '), { address: '0.0.0.0', invalid: null });
  });

  it('ignora un valor inválido y vuelve a 127.0.0.1', () => {
    assert.deepEqual(resolveApiBindAddress('todas'), { address: '127.0.0.1', invalid: 'todas' });
    assert.deepEqual(resolveApiBindAddress('300.1.1.1'), { address: '127.0.0.1', invalid: '300.1.1.1' });
  });
});

describe('postgresCredentials', () => {
  it('toma usuario, contraseña y base del DATABASE_URL', () => {
    assert.deepEqual(postgresCredentials('postgresql://ana:s%40cret@localhost:5432/fit'), {
      user: 'ana',
      password: 's@cret',
      database: 'fit',
    });
  });

  it('usa el DATABASE_URL de .env.example si no hay valor o no se puede leer', () => {
    const expected = { user: 'fittrack', password: 'fittrack', database: 'fittrack' };
    assert.deepEqual(postgresCredentials(undefined), expected);
    assert.deepEqual(postgresCredentials('no es url'), expected);
  });
});

describe('postgresRunArgs', () => {
  const args = postgresRunArgs({ credentials: { user: 'u', password: 'p', database: 'd' } });

  it('publica Postgres solo en 127.0.0.1:5432', () => {
    assert.deepEqual(publishedPorts(args), ['127.0.0.1:5432:5432']);
  });

  it('conecta el contenedor a la red fittrack-dev y conserva el volumen', () => {
    assert.equal(args[args.indexOf('--network') + 1], 'fittrack-dev');
    assert.ok(args.includes('fittrack-pgdata:/var/lib/postgresql/data'));
    assert.equal(args[args.indexOf('--name') + 1], 'fittrack-postgres');
    assert.equal(args.at(-1), 'postgres:16');
  });

  it('acepta nombres y puerto propios para pruebas', () => {
    const custom = postgresRunArgs({
      container: 'pg-x',
      network: 'net-x',
      volume: 'vol-x',
      hostPort: 5447,
      credentials: { user: 'u', password: 'p', database: 'd' },
    });
    assert.deepEqual(publishedPorts(custom), ['127.0.0.1:5447:5432']);
    assert.equal(custom[custom.indexOf('--network') + 1], 'net-x');
    assert.ok(custom.includes('vol-x:/var/lib/postgresql/data'));
  });
});

describe('containerDatabaseUrl', () => {
  it('cambia localhost por el contenedor de Postgres en la red propia', () => {
    assert.equal(
      containerDatabaseUrl('postgresql://fittrack:fittrack@localhost:5432/fittrack', 'fittrack-postgres'),
      'postgresql://fittrack:fittrack@fittrack-postgres:5432/fittrack',
    );
  });

  it('usa el puerto interno aunque el host use otro', () => {
    assert.equal(
      containerDatabaseUrl('postgresql://a:b@127.0.0.1:5447/x?schema=public', 'pg-x'),
      'postgresql://a:b@pg-x:5432/x?schema=public',
    );
  });

  it('respeta un host remoto', () => {
    const remote = 'postgresql://a:b@db.example.com:5432/x';
    assert.equal(containerDatabaseUrl(remote, 'fittrack-postgres'), remote);
  });
});

describe('apiRunArgs', () => {
  const base = {
    envFile: '/tmp/.env',
    extraEnv: [['FOO', 'bar']],
    databaseUrl: 'postgresql://a:b@fittrack-postgres:5432/x',
    port: 3000,
    image: 'fittrack-api:dev',
  };

  it('publica la API en 127.0.0.1 por defecto', () => {
    assert.deepEqual(publishedPorts(apiRunArgs(base)), ['127.0.0.1:3000:3000']);
  });

  it('publica en API_BIND_ADDRESS cuando se pide', () => {
    assert.deepEqual(publishedPorts(apiRunArgs({ ...base, bindAddress: '0.0.0.0' })), ['0.0.0.0:3000:3000']);
  });

  it('entra a la red fittrack-dev con DATABASE_URL y PORT', () => {
    const args = apiRunArgs(base);
    assert.equal(args[args.indexOf('--network') + 1], 'fittrack-dev');
    assert.ok(args.includes('DATABASE_URL=postgresql://a:b@fittrack-postgres:5432/x'));
    assert.ok(args.includes('PORT=3000'));
    assert.ok(args.includes('FOO=bar'));
    assert.equal(args.at(-1), 'fittrack-api:dev');
  });
});
