import type { FirebaseTokenVerifier } from '../../src/auth/firebase-token.verifier';
import { IdentityDeletionService } from '../../src/auth/identity-deletion.service';
import type { PrismaService } from '../../src/prisma/prisma.service';
import {
  createPendingIdentityTable,
  firebaseError,
  type PendingIdentityRow,
} from './identity-deletion.fakes';

describe('IdentityDeletionService (QA-06)', () => {
  function setup(options: {
    pending?: PendingIdentityRow[];
    profiles?: string[];
    deleteUser?: (uid: string) => Promise<void>;
    withoutDeleteUser?: boolean;
  }) {
    const table = createPendingIdentityTable(options.pending);
    const deleted: string[] = [];
    const db = {
      pendingIdentityDeletion: table,
      user: {
        findUnique: ({ where }: { where: { firebaseUid: string } }) =>
          Promise.resolve(
            options.profiles?.includes(where.firebaseUid) ? { id: 'u1' } : null,
          ),
      },
    };
    const verifier: FirebaseTokenVerifier = {
      verifyIdToken: async () => ({ uid: 'f1', email: 'a@test.com' }),
      ...(options.withoutDeleteUser
        ? {}
        : {
            deleteUser: async (uid: string) => {
              deleted.push(uid);
              await options.deleteUser?.(uid);
            },
          }),
    };
    return {
      service: new IdentityDeletionService(
        db as unknown as PrismaService,
        verifier,
      ),
      table,
      deleted,
    };
  }

  const marked = (uid: string): PendingIdentityRow => ({
    firebaseUid: uid,
    attempts: 0,
    lastError: null,
  });

  it('marca la identidad dentro de la transacción del borrado', async () => {
    const { service, table } = setup({});
    await service.markPending(
      { pendingIdentityDeletion: table } as never,
      'f1',
    );
    await service.markPending(
      { pendingIdentityDeletion: table } as never,
      'f1',
    );
    expect(table.rows).toEqual([marked('f1')]);
  });

  it('borra la identidad y quita la marca cuando Firebase responde', async () => {
    const { service, table, deleted } = setup({ pending: [marked('f1')] });
    await expect(service.attempt('f1')).resolves.toBe('completed');
    expect(deleted).toEqual(['f1']);
    expect(table.rows).toEqual([]);
  });

  it('conserva la marca con el código del error si Firebase falla', async () => {
    const { service, table } = setup({
      pending: [marked('f1')],
      deleteUser: async () => {
        throw firebaseError('auth/internal-error', 'Error con ana@test.com');
      },
    });
    await expect(service.attempt('f1')).resolves.toBe('pending');
    expect(table.rows).toEqual([
      { firebaseUid: 'f1', attempts: 1, lastError: 'auth/internal-error' },
    ]);
    // El mensaje puede traer datos personales: solo se guarda el código.
    expect(JSON.stringify(table.rows)).not.toContain('ana@test.com');
  });

  it('queda pendiente si el verificador no sabe borrar identidades', async () => {
    const { service, table } = setup({
      pending: [marked('f1')],
      withoutDeleteUser: true,
    });
    await expect(service.attempt('f1')).resolves.toBe('pending');
    expect(table.rows[0].attempts).toBe(1);
  });

  it('retryIfPending no hace nada si la identidad no está marcada', async () => {
    const { service, deleted } = setup({});
    await expect(service.retryIfPending('f1')).resolves.toBeNull();
    expect(deleted).toEqual([]);
  });

  it('retryIfPending reintenta una identidad marcada', async () => {
    const ok = setup({ pending: [marked('f1')] });
    await expect(ok.service.retryIfPending('f1')).resolves.toBe('completed');
    expect(ok.table.rows).toEqual([]);

    const failing = setup({
      pending: [marked('f1')],
      deleteUser: async () => {
        throw firebaseError('auth/network-request-failed');
      },
    });
    await expect(failing.service.retryIfPending('f1')).resolves.toBe('pending');
    expect(failing.table.rows[0].attempts).toBe(1);
  });

  it('nunca borra una identidad que volvió a tener perfil', async () => {
    const { service, table, deleted } = setup({
      pending: [marked('f1')],
      profiles: ['f1'],
    });
    await expect(service.retryIfPending('f1')).resolves.toBeNull();
    expect(deleted).toEqual([]);
    expect(table.rows).toEqual([]);
  });

  it('cancel quita la marca cuando la persona recrea su perfil', async () => {
    const { service, table } = setup({ pending: [marked('f1')] });
    await service.cancel('f1');
    expect(table.rows).toEqual([]);
  });
});
