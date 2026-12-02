import type { Config } from 'jest';
import { pathsToModuleNameMapper } from 'ts-jest';
import ts from 'typescript';

// Path aliases (e.g. the ones added by `nest g library`) live in tsconfig.json,
// so they are read from there instead of being duplicated here.
const { config: tsconfig } = ts.readConfigFile(
  './tsconfig.json',
  ts.sys.readFile,
);
const paths = tsconfig?.compilerOptions?.paths ?? {};

const config: Config = {
  moduleFileExtensions: ['js', 'json', 'ts'],
  rootDir: '.',
  testRegex: '.*\\.spec\\.ts$',
  transform: {
    '^.+\\.ts$': ['ts-jest', { tsconfig: 'tsconfig.spec.json', useESM: true }],
  },
  // NestJS 12 solo publica ESM: las pruebas corren en el modo ESM de Jest
  // (ver el script "test", que activa --experimental-vm-modules).
  extensionsToTreatAsEsm: ['.ts'],
  moduleNameMapper: {
    ...pathsToModuleNameMapper(paths, { prefix: '<rootDir>/' }),
    // firebase-admin arrastra `jose` (ESM puro); ver test/support/firebase-admin/app.ts.
    '^firebase-admin/(app|auth|messaging)$':
      '<rootDir>/test/support/firebase-admin/$1.ts',
    // @nestjs/throttler es CJS y requiere @nestjs/common (ESM); ver el archivo.
    '^@nestjs/throttler$': '<rootDir>/test/support/nestjs-throttler.ts',
  },
  collectCoverageFrom: [
    'src/**/*.(t|j)s',
    'libs/**/*.(t|j)s',
    'apps/**/*.(t|j)s',
  ],
  coverageDirectory: './coverage',
  testEnvironment: 'node',
};

export default config;
