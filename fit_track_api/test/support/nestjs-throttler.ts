/**
 * Carga el `@nestjs/throttler` REAL dentro de Jest (no es un doble).
 *
 * El paquete se publica en CommonJS y hace `require('@nestjs/common')`, que en
 * Nest 12 es ESM puro. En Node 22 el runtime de Jest no soporta `require(esm)`
 * y en Node 24 falla por ciclo al enlazar el grafo ESM. En producción Node lo
 * resuelve solo (require(esm) nativo desde 22.12); solo Jest necesita ayuda.
 *
 * Este módulo evalúa los archivos de `dist/` del paquete con un `require`
 * mínimo que entrega las MISMAS instancias de `@nestjs/common` y
 * `@nestjs/core` que usa el resto de la suite, así `Reflector`, `Injectable`
 * y `APP_GUARD` coinciden con los del contenedor de Nest.
 */
import * as nestCommon from '@nestjs/common';
import * as nestCore from '@nestjs/core';
import * as asyncHooks from 'node:async_hooks';
import * as crypto from 'node:crypto';
import { readFileSync } from 'node:fs';
import * as net from 'node:net';
import path from 'node:path';

type Throttler = typeof import('@nestjs/throttler');
type CjsModule = { exports: Record<string, unknown> };
type CjsFactory = (
  exports: Record<string, unknown>,
  require: (id: string) => unknown,
  module: CjsModule,
) => void;

const EXTERNALS: Record<string, unknown> = {
  '@nestjs/common': nestCommon,
  '@nestjs/core': nestCore,
  async_hooks: asyncHooks,
  crypto,
  'node:crypto': crypto,
  net,
};

const cache = new Map<string, CjsModule>();

function load(file: string): Record<string, unknown> {
  const cached = cache.get(file);
  if (cached) return cached.exports;

  const module: CjsModule = { exports: {} };
  cache.set(file, module);
  const requireFrom = (id: string): unknown => {
    if (id.startsWith('.')) {
      const target = path.resolve(path.dirname(file), id);
      return load(target.endsWith('.js') ? target : `${target}.js`);
    }
    if (id in EXTERNALS) return EXTERNALS[id];
    throw new Error(`nestjs-throttler (Jest): require no previsto "${id}"`);
  };
  // Evaluación controlada de los archivos de dist/ del paquete.
  const factory = new Function(
    'exports',
    'require',
    'module',
    readFileSync(file, 'utf8'),
  ) as CjsFactory;
  factory.call(module.exports, module.exports, requireFrom, module);
  return module.exports;
}

// Ruta directa (Jest corre con cwd en fit_track_api, igual que jest.config.ts
// al leer tsconfig.json): `createRequire().resolve` aplicaría el
// moduleNameMapper y devolvería este mismo archivo.
const entry = path.resolve(
  process.cwd(),
  'node_modules/@nestjs/throttler/dist/index.js',
);
const throttler = load(entry) as unknown as Throttler;

export const getOptionsToken: Throttler['getOptionsToken'] =
  throttler.getOptionsToken;
export const getStorageToken: Throttler['getStorageToken'] =
  throttler.getStorageToken;
export const InjectThrottlerOptions: Throttler['InjectThrottlerOptions'] =
  throttler.InjectThrottlerOptions;
export const InjectThrottlerStorage: Throttler['InjectThrottlerStorage'] =
  throttler.InjectThrottlerStorage;
export const normalizeIp: Throttler['normalizeIp'] = throttler.normalizeIp;
export const SkipThrottle: Throttler['SkipThrottle'] = throttler.SkipThrottle;
export const Throttle: Throttler['Throttle'] = throttler.Throttle;
export const ThrottlerException: Throttler['ThrottlerException'] =
  throttler.ThrottlerException;
export const ThrottlerGuard: Throttler['ThrottlerGuard'] =
  throttler.ThrottlerGuard;
export const ThrottlerModule: Throttler['ThrottlerModule'] =
  throttler.ThrottlerModule;
export const ThrottlerStorage: Throttler['ThrottlerStorage'] =
  throttler.ThrottlerStorage;
export const ThrottlerStorageService: Throttler['ThrottlerStorageService'] =
  throttler.ThrottlerStorageService;
