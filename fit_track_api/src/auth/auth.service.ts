import {
  ConflictException,
  Inject,
  Injectable,
  Logger,
  Optional,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import {
  type LoginEventContext,
  NotificationEventsService,
} from '../notifications/notification-events.service';
import { PrismaService } from '../prisma/prisma.service';
import { AuthUserDto } from './dto/auth-response.dto';
import { RegisterDto } from './dto/register.dto';
import {
  FIREBASE_TOKEN_VERIFIER,
  type FirebaseTokenVerifier,
  type VerifiedFirebaseToken,
} from './firebase-token.verifier';
import { IdentityDeletionService } from './identity-deletion.service';

/** `code` del cuerpo de error cuando el correo del token no está verificado. */
export const EMAIL_NOT_VERIFIED_CODE = 'EMAIL_NOT_VERIFIED';

/**
 * AUD-02: register y session vinculan la cuenta por correo, así que exigen
 * `email_verified === true`. Sin esto, alguien podía crear en Firebase una
 * cuenta email/contraseña con el correo de otra persona, llamar a register y
 * dejar a la persona real bloqueada con 409.
 */
function assertEmailVerified(verified: VerifiedFirebaseToken): void {
  if (verified.emailVerified !== true) {
    throw new UnauthorizedException({
      code: EMAIL_NOT_VERIFIED_CODE,
      message: 'Verifica tu correo electrónico para continuar.',
    });
  }
}

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);

  constructor(
    private readonly prisma: PrismaService,
    @Inject(FIREBASE_TOKEN_VERIFIER)
    private readonly verifier: FirebaseTokenVerifier,
    private readonly identityDeletion: IdentityDeletionService,
    @Optional()
    private readonly notificationEvents?: NotificationEventsService,
  ) {}

  /**
   * Crea el User de Postgres ligado al UID del ID token. Una identidad
   * huérfana (su perfil se eliminó y Firebase no borró la identidad) puede
   * volver a crear su perfil: el consentimiento nuevo cancela el borrado
   * pendiente de esa identidad (QA-06).
   */
  async register(idToken: string, dto: RegisterDto): Promise<AuthUserDto> {
    const verified = await this.verify(idToken);
    assertEmailVerified(verified);

    const byUid = await this.prisma.user.findUnique({
      where: { firebaseUid: verified.uid },
    });
    if (byUid) {
      throw new ConflictException('La cuenta Firebase ya esta registrada');
    }

    const byEmail = await this.prisma.user.findUnique({
      where: { email: verified.email },
    });
    if (byEmail) {
      throw new ConflictException('El correo ya esta registrado');
    }

    const byUsername = await this.prisma.user.findUnique({
      where: { username: dto.username },
    });
    if (byUsername) {
      throw new ConflictException('El usuario ya esta registrado');
    }

    let user;
    try {
      user = await this.prisma.user.create({
        data: {
          firebaseUid: verified.uid,
          email: verified.email,
          username: dto.username,
          displayName: dto.displayName,
          privacyConsentAt: new Date(),
          privacyNoticeVersion: dto.privacyNoticeVersion,
        },
      });
    } catch (error) {
      if (
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === 'P2002'
      ) {
        throw new ConflictException('El usuario ya esta registrado');
      }
      throw error;
    }

    await this.identityDeletion.cancel(verified.uid);
    return this.toDto(user);
  }

  /**
   * Resuelve el User por firebaseUid (post-login Firebase / Google).
   * Si el correo ya pertenece a otro firebaseUid, responde 409 (una cuenta
   * por correo; AUTH-02). No crea filas aquí: el alta va por `register`.
   * Dispara una notificación de seguridad NEW_LOGIN si el acceso/dispositivo
   * no se ha visto en la ventana activa, sin propagar fallos de notificación.
   *
   * QA-06: si la identidad quedó marcada para borrado tras eliminar la cuenta,
   * se reintenta aquí. Si Firebase la borra responde 401 «Cuenta eliminada»;
   * si vuelve a fallar responde 401 «Usuario no sincronizado» y la app ofrece
   * crear el perfil de nuevo.
   */
  async session(
    idToken: string,
    context?: LoginEventContext,
  ): Promise<AuthUserDto> {
    const verified = await this.verify(idToken);
    assertEmailVerified(verified);
    const user = await this.prisma.user.findUnique({
      where: { firebaseUid: verified.uid },
    });
    if (user) {
      const dto = this.toDto(user);
      await this.safeNotifyNewLogin(user.id, context);
      return dto;
    }

    if (
      (await this.identityDeletion.retryIfPending(verified.uid)) === 'completed'
    ) {
      throw new UnauthorizedException('Cuenta eliminada');
    }

    const byEmail = await this.prisma.user.findUnique({
      where: { email: verified.email },
    });
    if (byEmail) {
      throw new ConflictException(
        'El correo ya esta registrado con otra cuenta',
      );
    }

    throw new UnauthorizedException('Usuario no sincronizado');
  }

  /**
   * Punto de sincronización post-cambio o restablecimiento de contraseña en
   * Firebase Auth. Verifica el Bearer token y genera la notificación in-app
   * PASSWORD_CHANGED sin recibir ni almacenar contraseñas, hashes ni PII.
   */
  async confirmPasswordChanged(idToken: string): Promise<void> {
    const verified = await this.verify(idToken);
    const user = await this.prisma.user.findUnique({
      where: { firebaseUid: verified.uid },
    });
    if (!user) {
      throw new UnauthorizedException('Usuario no sincronizado');
    }

    await this.safeNotifyPasswordChanged(user.id);
  }

  private async safeNotifyNewLogin(
    userId: string,
    context?: LoginEventContext,
  ): Promise<void> {
    if (!this.notificationEvents) return;
    try {
      await this.notificationEvents.recordNewLoginIfNeeded(userId, context);
    } catch {
      this.logger.warn(
        'Error encapsulado al disparar notificación de seguridad NEW_LOGIN',
      );
    }
  }

  private async safeNotifyPasswordChanged(userId: string): Promise<void> {
    if (!this.notificationEvents) return;
    try {
      await this.notificationEvents.recordPasswordChanged(userId);
    } catch {
      this.logger.warn(
        'Error encapsulado al disparar notificación de seguridad PASSWORD_CHANGED',
      );
    }
  }

  /** Revoca refresh tokens de Firebase para el UID del Bearer. */
  async logout(idToken: string): Promise<void> {
    const verified = await this.verify(idToken);
    if (this.verifier.revokeRefreshTokens) {
      await this.verifier.revokeRefreshTokens(verified.uid);
    }
  }

  private async verify(idToken: string): Promise<VerifiedFirebaseToken> {
    try {
      return await this.verifier.verifyIdToken(idToken);
    } catch (error) {
      if (error instanceof ServiceUnavailableException) {
        throw error;
      }
      throw new UnauthorizedException('Token invalido');
    }
  }

  private toDto(user: {
    id: string;
    email: string;
    username: string;
    displayName: string;
    firebaseUid: string | null;
  }): AuthUserDto {
    if (!user.firebaseUid) {
      throw new UnauthorizedException('Usuario sin firebaseUid');
    }
    return {
      id: user.id,
      email: user.email,
      username: user.username,
      displayName: user.displayName,
      firebaseUid: user.firebaseUid,
    };
  }
}
