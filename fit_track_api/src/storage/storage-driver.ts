import type { Readable } from 'node:stream';

/** Metadatos públicos de un archivo guardado (lo que ve el cliente). */
export interface StoredFileView {
  id: string;
  originalName: string;
  mimeType: string;
  size: number;
}

export interface ReadFileResult {
  metadata: StoredFileView;
  stream: Readable;
}

/** Borrado en dos fases que usa la cancelación ARCO (`DELETE /users/me`). */
export interface StagedUserRemoval {
  commit: () => Promise<void>;
  rollback: () => Promise<void>;
}

/**
 * Contrato de un driver de almacenamiento (I-03). Cada archivo pertenece a un
 * `userId` y solo se resuelve con ese mismo `userId`: un id ajeno o
 * inexistente responde `NotFoundException` (404, sin filtrar existencia).
 */
export interface StorageDriver {
  save(userId: string, file: Express.Multer.File): Promise<StoredFileView>;
  read(userId: string, fileId: string): Promise<ReadFileResult>;
  remove(userId: string, fileId: string): Promise<void>;
  stageUserRemoval(userId: string): Promise<StagedUserRemoval>;
}

/** Los ids de archivo son UUID v4 generados por el servidor. */
export const FILE_ID_PATTERN = /^[0-9a-f-]{36}$/;

export type StorageDriverName = 'local' | 's3';

/** `STORAGE_DRIVER` normalizado; vacío equivale a `local`. */
export function resolveStorageDriverName(raw: unknown): StorageDriverName {
  const value = typeof raw === 'string' ? raw.trim().toLowerCase() : '';
  if (value === '' || value === 'local') return 'local';
  if (value === 's3') return 's3';
  throw new Error('STORAGE_DRIVER inválido: usa "local" o "s3"');
}
