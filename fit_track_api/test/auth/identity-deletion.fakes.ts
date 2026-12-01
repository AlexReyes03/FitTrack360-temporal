/**
 * Tabla `PendingIdentityDeletion` en memoria para las pruebas de QA-06.
 * Implementa solo las operaciones que usa IdentityDeletionService.
 */
export interface PendingIdentityRow {
  firebaseUid: string;
  attempts: number;
  lastError: string | null;
}

export function createPendingIdentityTable(initial: PendingIdentityRow[] = []) {
  const rows: PendingIdentityRow[] = initial.map((row) => ({ ...row }));
  return {
    rows,
    findUnique: ({ where }: { where: { firebaseUid: string } }) =>
      Promise.resolve(
        rows.find((row) => row.firebaseUid === where.firebaseUid) ?? null,
      ),
    upsert: ({
      where,
    }: {
      where: { firebaseUid: string };
      create: { firebaseUid: string };
      update: Record<string, never>;
    }) => {
      let row = rows.find((r) => r.firebaseUid === where.firebaseUid);
      if (!row) {
        row = { firebaseUid: where.firebaseUid, attempts: 0, lastError: null };
        rows.push(row);
      }
      return Promise.resolve(row);
    },
    update: ({
      where,
      data,
    }: {
      where: { firebaseUid: string };
      data: { attempts: { increment: number }; lastError: string };
    }) => {
      const row = rows.find((r) => r.firebaseUid === where.firebaseUid);
      if (!row) return Promise.reject(new Error('Registro inexistente'));
      row.attempts += data.attempts.increment;
      row.lastError = data.lastError;
      return Promise.resolve(row);
    },
    deleteMany: ({ where }: { where: { firebaseUid: string } }) => {
      const before = rows.length;
      for (let i = rows.length - 1; i >= 0; i--) {
        if (rows[i].firebaseUid === where.firebaseUid) rows.splice(i, 1);
      }
      return Promise.resolve({ count: before - rows.length });
    },
  };
}

/** Error con `code` como los que lanza firebase-admin. */
export function firebaseError(code: string, message = code): Error {
  return Object.assign(new Error(message), { code });
}
