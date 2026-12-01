import {
  applyDecorators,
  Injectable,
  Module,
  UseGuards,
  type ExecutionContext,
} from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import {
  normalizeIp,
  Throttle,
  ThrottlerGuard,
  ThrottlerModule,
} from '@nestjs/throttler';
import { readRateLimitSettings } from './rate-limit.config';

/**
 * Dos throttlers con nombre que se reparten por fase del pipeline de Nest:
 *
 * - `default` (por IP) lo aplica el guard global (`APP_GUARD`). Los guards
 *   globales corren ANTES que `@UseGuards(JwtAuthGuard)` del controller, así
 *   que en esa fase `req.user` todavía no existe.
 * - `user` (por usuario) lo aplica `UserThrottlerGuard`, que se declara en el
 *   handler después de `JwtAuthGuard` y por eso ya ve `req.user.sub`.
 *
 * Cada throttler se salta en la fase que no le toca (`skipIf`), de modo que
 * una petición cuenta una vez en el cupo por IP y una vez en el cupo por usuario.
 */
export const IP_THROTTLER = 'default';
export const USER_THROTTLER = 'user';

type TrackableRequest = { user?: { sub?: string }; ip?: string };

function requestOf(context: ExecutionContext): TrackableRequest {
  return context.switchToHttp().getRequest<TrackableRequest>();
}

function isAuthenticated(context: ExecutionContext): boolean {
  return Boolean(requestOf(context).user?.sub);
}

/** Id del usuario autenticado si existe; si no, la IP (IPv6 agrupada en /64). */
export function trackByUserOrIp(req: TrackableRequest): string {
  const userId = req.user?.sub;
  if (userId) return `user:${userId}`;
  return `ip:${normalizeIp(req.ip ?? 'unknown')}`;
}

@Module({
  imports: [
    ThrottlerModule.forRoot({
      getTracker: (req) => trackByUserOrIp(req as TrackableRequest),
      throttlers: [
        {
          name: IP_THROTTLER,
          limit: () => readRateLimitSettings().global.limit,
          ttl: () => readRateLimitSettings().global.ttlMs,
          skipIf: isAuthenticated,
        },
        {
          name: USER_THROTTLER,
          // Solo se usa con @Throttle en la ruta; este valor es un respaldo.
          limit: () => readRateLimitSettings().foodsPerUser.limit,
          ttl: () => readRateLimitSettings().foodsPerUser.ttlMs,
          skipIf: (context) => !isAuthenticated(context),
        },
      ],
    }),
  ],
})
export class RateLimitModule {}

/** Guard global por IP. Se registra en AppModule (y en las pruebas). */
export const RATE_LIMIT_APP_GUARD = {
  provide: APP_GUARD,
  useClass: ThrottlerGuard,
};

/**
 * Guard por usuario: va en el handler, después de `JwtAuthGuard` (los guards
 * de clase corren antes que los de método). Sin `req.user` no limita nada.
 */
@Injectable()
export class UserThrottlerGuard extends ThrottlerGuard {
  protected override shouldSkip(context: ExecutionContext): Promise<boolean> {
    return Promise.resolve(!isAuthenticated(context));
  }
}

/** Auth sin sesión (`/auth/*`): límite estricto por IP. */
export const AuthRateLimit = (): MethodDecorator & ClassDecorator =>
  Throttle({
    [IP_THROTTLER]: {
      limit: () => readRateLimitSettings().auth.limit,
      ttl: () => readRateLimitSettings().auth.ttlMs,
    },
  });

/** `/auth/register`: el más estricto por IP (enumeración de usernames). */
export const RegisterRateLimit = (): MethodDecorator & ClassDecorator =>
  Throttle({
    [IP_THROTTLER]: {
      limit: () => readRateLimitSettings().authRegister.limit,
      ttl: () => readRateLimitSettings().authRegister.ttlMs,
    },
  });

/** Búsqueda USDA: límite por usuario autenticado. */
export const FoodsUserRateLimit = (): MethodDecorator =>
  applyDecorators(
    UseGuards(UserThrottlerGuard),
    Throttle({
      [USER_THROTTLER]: {
        limit: () => readRateLimitSettings().foodsPerUser.limit,
        ttl: () => readRateLimitSettings().foodsPerUser.ttlMs,
      },
    }),
  );

/** Subidas de archivos: límite por usuario autenticado. */
export const UploadUserRateLimit = (): MethodDecorator =>
  applyDecorators(
    UseGuards(UserThrottlerGuard),
    Throttle({
      [USER_THROTTLER]: {
        limit: () => readRateLimitSettings().uploadsPerUser.limit,
        ttl: () => readRateLimitSettings().uploadsPerUser.ttlMs,
      },
    }),
  );
