import { NotFoundException, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { FirebaseTokenVerifier } from '../../src/auth/firebase-token.verifier';
import { IdentityDeletionService } from '../../src/auth/identity-deletion.service';
import { RegisterDto } from '../../src/auth/dto/register.dto';
import { ConsentDto } from '../../src/privacy/dto/consent.dto';
import { PrivacyService } from '../../src/privacy/privacy.service';
import { PrismaService } from '../../src/prisma/prisma.service';
import { StorageService } from '../../src/storage/storage.service';
import {
  createPendingIdentityTable,
  firebaseError,
} from '../auth/identity-deletion.fakes';

/** Campos de primer nivel que la exportación ARCO puede pedir a Prisma. */
const EXPORT_ALLOWED_FIELDS = [
  'id',
  'email',
  'username',
  'displayName',
  'privacyConsentAt',
  'privacyNoticeVersion',
  'createdAt',
  'updatedAt',
  'settings',
  'workoutSessions',
  'routines',
  'mealLogs',
  'bodyMetrics',
  'photos',
] as const;

/** Metadatos de foto exportables (sin `storageKey` ni `userId`). */
const EXPORT_ALLOWED_PHOTO_FIELDS = [
  'id',
  'mimeType',
  'sizeBytes',
  'width',
  'height',
  'mealId',
  'metricId',
  'createdAt',
] as const;

/** Nombres que nunca deben aparecer en el `select` de la exportación. */
const FORBIDDEN_EXPORT_FIELDS = [
  'passwordHash',
  'firebaseUid',
  'refreshTokens',
  'passwordResetCodes',
  'deviceTokens',
  'storageKey',
  'userId',
] as const;

function exportPhotoSelect(select: Record<string, unknown>) {
  const photos = select.photos as { select?: Record<string, unknown> };
  expect(photos.select).toBeDefined();
  return photos.select ?? {};
}

describe('Privacidad', () => {
  function setup(
    failIdentity: false | true | 'user-not-found' = false,
    failDb = false,
  ) {
    const calls: string[] = [];
    const exportSelects: Record<string, unknown>[] = [];
    const pending = createPendingIdentityTable();
    const db = {
      pendingIdentityDeletion: {
        ...pending,
        upsert: (args: Parameters<typeof pending.upsert>[0]) => {
          calls.push('mark-pending');
          return pending.upsert(args);
        },
        update: (args: Parameters<typeof pending.update>[0]) => {
          calls.push('record-failure');
          return pending.update(args);
        },
        deleteMany: (args: Parameters<typeof pending.deleteMany>[0]) => {
          calls.push('clear-pending');
          return pending.deleteMany(args);
        },
      },
      user: {
        findUnique: ({ select }: { select?: Record<string, unknown> }) => {
          // La exportación es la única lectura que selecciona `email`.
          if (select?.email) exportSelects.push(select);
          return Promise.resolve(
            !select
              ? null
              : select.firebaseUid
                ? { id: 'u1', firebaseUid: 'firebase1' }
                : {
                    id: 'u1',
                    email: 'u@example.test',
                    workoutSessions: [{ sets: [] }],
                    routines: [],
                    mealLogs: [],
                    photos: [],
                    bodyMetrics: [],
                  },
          );
        },
        update: ({ data }: { data: unknown }) => {
          calls.push('consent');
          return Promise.resolve(data);
        },
        delete: () => {
          calls.push('delete-db');
          if (failDb) throw new Error('base de datos no disponible');
          return Promise.resolve({});
        },
      },
      $transaction: async (fn: (tx: unknown) => Promise<unknown>) => {
        const result = await fn(db);
        calls.push('transaction-commit');
        return result;
      },
    };
    const storage = {
      stageUserRemoval: () => {
        calls.push('stage');
        return Promise.resolve({
          commit: async () => {
            calls.push('files-commit');
          },
          rollback: async () => {
            calls.push('files-rollback');
          },
        });
      },
    };
    const verifier = {
      verifyIdToken: async () => ({
        uid: 'firebase1',
        email: 'u@example.test',
      }),
      deleteUser: async () => {
        calls.push('delete-identity');
        if (failIdentity === 'user-not-found') {
          // FirebaseAdminTokenVerifier ya traduce user-not-found a éxito.
          return;
        }
        if (failIdentity) throw firebaseError('auth/internal-error');
      },
    };
    return {
      service: new PrivacyService(
        db as unknown as PrismaService,
        storage as unknown as StorageService,
        verifier as FirebaseTokenVerifier,
        new IdentityDeletionService(
          db as unknown as PrismaService,
          verifier as FirebaseTokenVerifier,
        ),
      ),
      calls,
      pending,
      exportSelects,
    };
  }
  it('H-19f de QA7: el aviso usa lenguaje claro y conserva lo que informa', () => {
    const { service } = setup();
    const text = service
      .notice()
      .sections.map((section) => section.text)
      .join(' ');
    // Sin jerga técnica.
    expect(text).not.toMatch(/\bAPI\b|EXIF|reencod|Firebase Auth/i);
    // Qué datos.
    for (const data of [
      'nombre',
      'correo',
      'sesiones de entrenamiento',
      'series',
      'rutinas',
      'comidas',
      'medidas corporales',
      'fotos',
    ]) {
      expect(text).toContain(data);
    }
    // Para qué, dónde, quién gestiona el acceso y cómo exportar o borrar.
    expect(text).toContain('para mostrarte tu historial');
    expect(text).toContain('servidor de FitTrack360');
    expect(text).toContain('quitamos los datos ocultos');
    expect(text).toContain('Firebase');
    expect(text).toContain('«Exportar mis datos»');
    expect(text).toContain('«Eliminar mi cuenta»');
  });

  it('publica la versión actual sin marcadores y la exige al registrarse', async () => {
    const { service } = setup();
    expect(service.notice().version).toBe('2');
    expect(JSON.stringify(service.notice())).not.toMatch(/\[[A-ZÁÉÍÓÚ ]+\]/);
    const register = plainToInstance(RegisterDto, {
      username: 'ana',
      displayName: 'Ana',
      privacyConsent: true,
      privacyNoticeVersion: '1',
    });
    expect(await validate(register)).not.toHaveLength(0);
    register.privacyNoticeVersion = '2';
    expect(await validate(register)).toHaveLength(0);
  });
  it('rechaza una solicitud para otro usuario con 404', async () => {
    const { service, calls } = setup();
    await expect(service.exportData('u1', 'u2')).rejects.toBeInstanceOf(
      NotFoundException,
    );
    await expect(service.removeAccount('u1', 'u2')).rejects.toBeInstanceOf(
      NotFoundException,
    );
    await expect(
      service.consent('u1', 'u2', { consent: true, version: '2' }),
    ).rejects.toBeInstanceOf(NotFoundException);
    expect(calls).toEqual([]);
  });
  it('exige consentimiento y versión actuales y registra fecha', async () => {
    expect(
      await validate(
        plainToInstance(ConsentDto, { consent: false, version: '1' }),
      ),
    ).not.toHaveLength(0);
    const { service } = setup();
    const result = await service.consent('u1', 'u1', {
      consent: true,
      version: '2',
    });
    expect(result.privacyNoticeVersion).toBe('2');
    expect(result.privacyConsentAt).toBeInstanceOf(Date);
  });
  it('exporta datos legibles sin secretos de autenticación', async () => {
    const { service, exportSelects } = setup();
    const result = await service.exportData('u1', 'u1');
    // AUD-16: el mock no devuelve secretos, así que la garantía real está en
    // el `select` que se manda a Prisma. Lista blanca: cualquier campo nuevo
    // (passwordHash, firebaseUid, tokens…) rompe la prueba hasta revisarlo.
    expect(exportSelects).toHaveLength(1);
    expect(Object.keys(exportSelects[0]).sort()).toEqual(
      [...EXPORT_ALLOWED_FIELDS].sort(),
    );
    expect(Object.keys(exportPhotoSelect(exportSelects[0])).sort()).toEqual(
      [...EXPORT_ALLOWED_PHOTO_FIELDS].sort(),
    );
    for (const secret of FORBIDDEN_EXPORT_FIELDS) {
      expect(JSON.stringify(exportSelects[0])).not.toContain(`"${secret}"`);
    }
    expect(result.data).toMatchObject({
      id: 'u1',
      email: 'u@example.test',
      workoutSessions: [{ sets: [] }],
    });
    expect(JSON.stringify(result)).not.toContain('passwordHash');
    expect(JSON.stringify(result)).not.toContain('firebaseUid');
  });
  it('elimina datos, identidad y archivos', async () => {
    const { service, calls, pending } = setup();
    await expect(service.removeAccount('u1', 'u1')).resolves.toEqual({
      identityDeletion: 'completed',
    });
    expect(calls).toEqual([
      'stage',
      'delete-db',
      'mark-pending',
      'transaction-commit',
      'delete-identity',
      'clear-pending',
      'files-commit',
    ]);
    expect(pending.rows).toEqual([]);
  });
  it('QA-06: si Firebase falla tras el commit, responde pendiente y deja la identidad marcada', async () => {
    const { service, calls, pending } = setup(true);
    await expect(service.removeAccount('u1', 'u1')).resolves.toEqual({
      identityDeletion: 'pending',
    });
    expect(calls).toEqual([
      'stage',
      'delete-db',
      'mark-pending',
      'transaction-commit',
      'delete-identity',
      'record-failure',
      'files-commit',
    ]);
    expect(pending.rows).toEqual([
      {
        firebaseUid: 'firebase1',
        attempts: 1,
        lastError: 'auth/internal-error',
      },
    ]);
  });
  it('QA-06: una identidad que Firebase ya no tiene cuenta como borrada', async () => {
    const { service, pending } = setup('user-not-found');
    await expect(service.removeAccount('u1', 'u1')).resolves.toEqual({
      identityDeletion: 'completed',
    });
    expect(pending.rows).toEqual([]);
  });
  it('restaura archivos y no elimina la identidad si falla la base de datos', async () => {
    const { service, calls, pending } = setup(false, true);
    await expect(service.removeAccount('u1', 'u1')).rejects.toThrow(
      'base de datos no disponible',
    );
    expect(calls).toEqual(['stage', 'delete-db', 'files-rollback']);
    expect(pending.rows).toEqual([]);
  });
  it('no borra datos si no se puede eliminar la identidad', async () => {
    const storage = {
      stageUserRemoval: () => {
        throw new Error('no debe llamarse');
      },
    };
    const db = {
      user: {
        findUnique: () => Promise.resolve({ id: 'u1', firebaseUid: 'f1' }),
      },
    };
    const verifier = {
      verifyIdToken: async () => ({ uid: 'f1', email: 'u@example.test' }),
    };
    const service = new PrivacyService(
      db as unknown as PrismaService,
      storage as unknown as StorageService,
      verifier,
      new IdentityDeletionService(db as unknown as PrismaService, verifier),
    );
    await expect(service.removeAccount('u1', 'u1')).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
  });
  it('el almacenamiento restaura o elimina el archivo preparado', async () => {
    const dir = await mkdtemp(join(tmpdir(), 'fittrack-arco-test-'));
    try {
      const storage = new StorageService(
        new ConfigService({ UPLOAD_DIR: dir }),
      );
      const file = await storage.save('u1', {
        originalname: 'foto.jpg',
        mimetype: 'image/jpeg',
        size: 3,
        buffer: Buffer.from('abc'),
      } as Express.Multer.File);
      const staged = await storage.stageUserRemoval('u1');
      await expect(storage.read('u1', file.id)).rejects.toBeInstanceOf(
        NotFoundException,
      );
      await staged.rollback();
      const restored = await storage.read('u1', file.id);
      expect(restored.metadata.id).toBe(file.id);
      for await (const _chunk of restored.stream) {
        /* consumir el archivo antes de moverlo */
      }
      const stagedAgain = await storage.stageUserRemoval('u1');
      await stagedAgain.commit();
      await expect(storage.read('u1', file.id)).rejects.toBeInstanceOf(
        NotFoundException,
      );
    } finally {
      await rm(dir, { recursive: true, force: true });
    }
  });
});
