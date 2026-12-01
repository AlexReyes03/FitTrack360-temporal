import { forwardRef, Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { NotificationsModule } from '../notifications/notifications.module';
import { PrismaModule } from '../prisma/prisma.module';
import { assertMockAllowed, normalizeMode } from '../config/env';
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { FirebaseAdminTokenVerifier } from './firebase-admin.verifier';
import { FirebaseAuthGuard } from './firebase-auth.guard';
import { IdentityDeletionService } from './identity-deletion.service';
import {
  FIREBASE_TOKEN_VERIFIER,
  MockFirebaseTokenVerifier,
  type FirebaseTokenVerifier,
} from './firebase-token.verifier';

/**
 * Defensa en profundidad (AUD-01): `validateEnv` ya rechaza mock en producción,
 * pero si se omite esa validación el factory tampoco crea el verifier mock.
 */
export function createTokenVerifier(
  config: ConfigService,
): FirebaseTokenVerifier {
  const mode = normalizeMode(config.get<string>('FIREBASE_AUTH_MODE'));
  if (mode === 'mock') {
    assertMockAllowed('FIREBASE_AUTH_MODE', config.get<string>('NODE_ENV'));
    return new MockFirebaseTokenVerifier();
  }
  return new FirebaseAdminTokenVerifier(config);
}

@Module({
  imports: [ConfigModule, PrismaModule, forwardRef(() => NotificationsModule)],
  controllers: [AuthController],
  providers: [
    AuthService,
    FirebaseAuthGuard,
    IdentityDeletionService,
    {
      provide: FIREBASE_TOKEN_VERIFIER,
      inject: [ConfigService],
      useFactory: createTokenVerifier,
    },
  ],
  // JwtAuthGuard es alias de FirebaseAuthGuard (misma clase).
  exports: [
    FirebaseAuthGuard,
    FIREBASE_TOKEN_VERIFIER,
    IdentityDeletionService,
  ],
})
export class AuthModule {}
