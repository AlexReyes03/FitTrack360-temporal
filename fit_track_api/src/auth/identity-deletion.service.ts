import { Inject, Injectable, Logger } from '@nestjs/common';
import type { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  FIREBASE_TOKEN_VERIFIER,
  type FirebaseTokenVerifier,
} from './firebase-token.verifier';

/** Resultado del borrado de la identidad de Firebase (QA-06, I-08). */
export type IdentityDeletionStatus = 'completed' | 'pending';

/**
 * Borrado recuperable de identidades de Firebase (QA-06).
 *
 * La cancelación ARCO borra primero el perfil en PostgreSQL y después la
 * identidad en Firebase, fuera de la transacción (I-07). Para que una falla
 * de Firebase no deje a la persona atrapada, la transacción registra la
 * identidad en `PendingIdentityDeletion`; esa marca se quita cuando Firebase
 * confirma el borrado, cuando la identidad vuelve a iniciar sesión y el
 * reintento funciona, o cuando la persona decide recrear su perfil.
 */
@Injectable()
export class IdentityDeletionService {
  private readonly logger = new Logger(IdentityDeletionService.name);

  constructor(
    private readonly prisma: PrismaService,
    @Inject(FIREBASE_TOKEN_VERIFIER)
    private readonly verifier: FirebaseTokenVerifier,
  ) {}

  /** Marca la identidad dentro de la transacción que borra el User. */
  async markPending(
    tx: Prisma.TransactionClient,
    firebaseUid: string,
  ): Promise<void> {
    await tx.pendingIdentityDeletion.upsert({
      where: { firebaseUid },
      create: { firebaseUid },
      update: {},
    });
  }

  /**
   * Pide a Firebase borrar la identidad. Nunca lanza: si falla, deja la marca
   * con el código del error y responde `pending`.
   */
  async attempt(firebaseUid: string): Promise<IdentityDeletionStatus> {
    try {
      if (!this.verifier.deleteUser) {
        throw new Error('El verificador no permite eliminar identidades');
      }
      await this.verifier.deleteUser(firebaseUid);
    } catch (error) {
      await this.recordFailure(firebaseUid, error);
      return 'pending';
    }
    await this.cancel(firebaseUid);
    return 'completed';
  }

  /**
   * Reintenta el borrado si la identidad quedó marcada. Devuelve `null` si
   * no hay marca. Si la identidad volvió a tener perfil, solo quita la marca:
   * nunca borra una identidad en uso.
   */
  async retryIfPending(
    firebaseUid: string,
  ): Promise<IdentityDeletionStatus | null> {
    const pending = await this.prisma.pendingIdentityDeletion.findUnique({
      where: { firebaseUid },
    });
    if (!pending) return null;
    const profile = await this.prisma.user.findUnique({
      where: { firebaseUid },
    });
    if (profile) {
      await this.cancel(firebaseUid);
      return null;
    }
    return this.attempt(firebaseUid);
  }

  /** Quita la marca (identidad ya borrada o perfil recreado). */
  async cancel(firebaseUid: string): Promise<void> {
    try {
      await this.prisma.pendingIdentityDeletion.deleteMany({
        where: { firebaseUid },
      });
    } catch {
      // retryIfPending vuelve a revisar el perfil antes de borrar.
      this.logger.warn('No se pudo quitar la marca de borrado de identidad');
    }
  }

  private async recordFailure(
    firebaseUid: string,
    error: unknown,
  ): Promise<void> {
    const code = errorCode(error);
    this.logger.warn(`Borrado de identidad pendiente: ${code}`);
    try {
      await this.prisma.pendingIdentityDeletion.update({
        where: { firebaseUid },
        data: { attempts: { increment: 1 }, lastError: code },
      });
    } catch {
      this.logger.warn('No se pudo registrar el intento de borrado');
    }
  }
}

/** Solo el código o el tipo del error: el mensaje puede traer datos personales. */
function errorCode(error: unknown): string {
  if (typeof error === 'object' && error !== null) {
    const code = (error as { code?: unknown }).code;
    if (typeof code === 'string' && code.length > 0) return code.slice(0, 100);
    if (error instanceof Error) return error.name;
  }
  return 'unknown';
}
