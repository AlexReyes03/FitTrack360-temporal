import { UnauthorizedException } from '@nestjs/common';
import type { FirebaseTokenVerifier } from '../../src/auth/firebase-token.verifier';
import type { IdentityDeletionService } from '../../src/auth/identity-deletion.service';
import { MePrivacyController } from '../../src/privacy/privacy.controller';
import {
  NOTICE_VERSION,
  PrivacyService,
} from '../../src/privacy/privacy.service';
import { PrismaService } from '../../src/prisma/prisma.service';
import { StorageService } from '../../src/storage/storage.service';
import type { AuthenticatedRequest } from '../../src/auth/jwt-auth.guard';

/**
 * QA-05 (#285): la app consulta el consentimiento ya registrado para no
 * volver a pedirlo cuando la versión aceptada es la vigente (pendiente de #181).
 */
describe('Privacidad: consulta del consentimiento registrado', () => {
  const acceptedAt = new Date('2026-11-20T10:00:00.000Z');

  function setup(users: Record<string, { version: string }>) {
    const queries: unknown[] = [];
    const db = {
      user: {
        findUnique: (args: {
          where: { id: string };
          select: Record<string, boolean>;
        }) => {
          queries.push(args);
          const user = users[args.where.id];
          return Promise.resolve(
            user
              ? {
                  privacyNoticeVersion: user.version,
                  privacyConsentAt: acceptedAt,
                }
              : null,
          );
        },
      },
    };
    const service = new PrivacyService(
      db as unknown as PrismaService,
      {} as StorageService,
      {} as FirebaseTokenVerifier,
      {} as IdentityDeletionService,
    );
    return { service, queries };
  }

  it('indica que el consentimiento está vigente si aceptó la versión actual', async () => {
    const { service, queries } = setup({ u1: { version: NOTICE_VERSION } });

    await expect(service.consentStatus('u1')).resolves.toEqual({
      privacyNoticeVersion: NOTICE_VERSION,
      privacyConsentAt: acceptedAt,
      currentVersion: NOTICE_VERSION,
      upToDate: true,
    });
    // S4: solo se consulta la fila del usuario del token y sin secretos.
    expect(queries).toEqual([
      {
        where: { id: 'u1' },
        select: { privacyNoticeVersion: true, privacyConsentAt: true },
      },
    ]);
  });

  it('marca como no vigente una versión anterior del aviso', async () => {
    const { service } = setup({ u1: { version: '1' } });

    const status = await service.consentStatus('u1');

    expect(status.privacyNoticeVersion).toBe('1');
    expect(status.currentVersion).toBe(NOTICE_VERSION);
    expect(status.upToDate).toBe(false);
  });

  it('responde 401 si el usuario del token ya no existe', async () => {
    const { service } = setup({});
    await expect(service.consentStatus('nadie')).rejects.toBeInstanceOf(
      UnauthorizedException,
    );
  });

  it('GET /users/me/privacy-consent usa el usuario del token', async () => {
    const { service, queries } = setup({ u1: { version: NOTICE_VERSION } });
    const controller = new MePrivacyController(service);

    await controller.consentStatus({
      user: { sub: 'u1' },
    } as unknown as AuthenticatedRequest);
    expect(queries).toHaveLength(1);

    expect(() =>
      controller.consentStatus({} as unknown as AuthenticatedRequest),
    ).toThrow(UnauthorizedException);
  });
});
