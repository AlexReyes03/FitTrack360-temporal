import {
  Inject,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import {
  FIREBASE_TOKEN_VERIFIER,
  type FirebaseTokenVerifier,
} from '../auth/firebase-token.verifier';
import {
  IdentityDeletionService,
  type IdentityDeletionStatus,
} from '../auth/identity-deletion.service';
import { PrismaService } from '../prisma/prisma.service';
import { StorageService } from '../storage/storage.service';
import { ConsentDto } from './dto/consent.dto';

export const NOTICE_VERSION = '2';
@Injectable()
export class PrivacyService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly storage: StorageService,
    @Inject(FIREBASE_TOKEN_VERIFIER)
    private readonly verifier: FirebaseTokenVerifier,
    private readonly identityDeletion: IdentityDeletionService,
  ) {}
  notice() {
    return {
      version: NOTICE_VERSION,
      date: '2026-11-16',
      sections: [
        {
          title: 'Cuenta',
          text: 'Guardamos tu nombre, tu usuario, tu correo y la fecha en que aceptas este aviso para crear y administrar tu cuenta. El inicio de sesión lo maneja Firebase, un servicio de Google que comprueba tu correo y contraseña o tu cuenta de Google.',
        },
        {
          title: 'Registros',
          text: 'Guardamos lo que registras en la app: sesiones de entrenamiento con sus series, rutinas, comidas, medidas corporales y las fotos que subas. Los usamos para mostrarte tu historial y tu progreso, y se guardan en el servidor de FitTrack360. Antes de guardar una foto le quitamos los datos ocultos que trae el archivo, como el lugar donde se tomó o el modelo del teléfono.',
        },
        {
          title: 'Acceso y eliminación',
          text: 'En Perfil, «Exportar mis datos» te da una copia de todos tus registros y «Eliminar mi cuenta» elimina tu cuenta, tus registros y tus fotos, y pide a Firebase que elimine tu acceso.',
        },
        {
          title: 'Salud',
          text: 'FitTrack360 registra información y no sustituye la atención médica ni nutricional.',
        },
      ],
    };
  }
  async consent(actor: string, target: string, dto: ConsentDto) {
    await this.owned(actor, target);
    if (dto.consent !== true || dto.version !== NOTICE_VERSION)
      throw new NotFoundException('Versión de aviso no encontrada');
    const user = await this.prisma.user.update({
      where: { id: actor },
      data: {
        privacyConsentAt: new Date(),
        privacyNoticeVersion: NOTICE_VERSION,
      },
      select: { privacyConsentAt: true, privacyNoticeVersion: true },
    });
    return user;
  }
  /**
   * Consentimiento registrado por el usuario del token. `upToDate` indica si
   * la versión aceptada es la vigente, para no volver a pedirlo (#285).
   */
  async consentStatus(actor: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: actor },
      select: { privacyNoticeVersion: true, privacyConsentAt: true },
    });
    if (!user) throw new UnauthorizedException('Token inválido');
    return {
      privacyNoticeVersion: user.privacyNoticeVersion,
      privacyConsentAt: user.privacyConsentAt,
      currentVersion: NOTICE_VERSION,
      upToDate: user.privacyNoticeVersion === NOTICE_VERSION,
    };
  }
  async exportData(actor: string, target: string) {
    await this.owned(actor, target);
    const user = await this.prisma.user.findUnique({
      where: { id: actor },
      select: {
        id: true,
        email: true,
        username: true,
        displayName: true,
        privacyConsentAt: true,
        privacyNoticeVersion: true,
        createdAt: true,
        updatedAt: true,
        settings: true,
        workoutSessions: {
          include: { sets: { orderBy: { order: 'asc' } } },
          orderBy: { startedAt: 'asc' },
        },
        routines: {
          include: { exercises: { orderBy: { position: 'asc' } } },
          orderBy: { createdAt: 'asc' },
        },
        mealLogs: { include: { items: true }, orderBy: { eatenAt: 'asc' } },
        bodyMetrics: { orderBy: { measuredAt: 'asc' } },
        photos: {
          select: {
            id: true,
            mimeType: true,
            sizeBytes: true,
            width: true,
            height: true,
            mealId: true,
            metricId: true,
            createdAt: true,
          },
        },
      },
    });
    if (!user) throw new NotFoundException('Usuario no encontrado');
    return { exportedAt: new Date().toISOString(), data: user };
  }
  /**
   * Cancelación ARCO (I-07, I-08). Borra el perfil y marca la identidad en la
   * misma transacción; después pide a Firebase borrar la identidad. Si
   * Firebase falla, los datos ya están borrados y la identidad queda marcada
   * para reintento: responde `pending` en lugar de un error.
   */
  async removeAccount(
    actor: string,
    target: string,
  ): Promise<{ identityDeletion: IdentityDeletionStatus }> {
    const user = await this.owned(actor, target);
    if (user.firebaseUid && !this.verifier.deleteUser)
      throw new ServiceUnavailableException(
        'El servicio de identidad no permite eliminar la cuenta',
      );
    const files = await this.storage.stageUserRemoval(actor);
    try {
      await this.prisma.$transaction(async (tx) => {
        await tx.user.delete({ where: { id: actor } });
        if (user.firebaseUid)
          await this.identityDeletion.markPending(tx, user.firebaseUid);
      });
    } catch (error) {
      await files.rollback();
      throw error;
    }
    try {
      const identityDeletion = user.firebaseUid
        ? await this.identityDeletion.attempt(user.firebaseUid)
        : 'completed';
      return { identityDeletion };
    } finally {
      await files.commit();
    }
  }
  private async owned(actor: string, target: string) {
    if (actor !== target) throw new NotFoundException('Usuario no encontrado');
    const user = await this.prisma.user.findUnique({
      where: { id: actor },
      select: { id: true, firebaseUid: true },
    });
    if (!user) throw new NotFoundException('Usuario no encontrado');
    return user;
  }
}
