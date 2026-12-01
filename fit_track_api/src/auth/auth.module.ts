import { forwardRef, Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { NotificationsModule } from '../notifications/notifications.module';
import { PrismaModule } from '../prisma/prisma.module';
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

function createTokenVerifier(config: ConfigService): FirebaseTokenVerifier {
  const mode = (
    config.get<string>('FIREBASE_AUTH_MODE') ?? 'admin'
  ).toLowerCase();
  if (mode === 'mock') {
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
