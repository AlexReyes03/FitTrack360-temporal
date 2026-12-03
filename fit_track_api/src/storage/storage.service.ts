import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { S3Client } from '@aws-sdk/client-s3';
import { LocalStorageDriver } from './local-storage.driver';
import { S3StorageDriver } from './s3-storage.driver';
import {
  resolveStorageDriverName,
  type ReadFileResult,
  type StagedUserRemoval,
  type StorageDriver,
  type StoredFileView,
} from './storage-driver';

export type { ReadFileResult, StoredFileView } from './storage-driver';

/**
 * Elige el driver con `STORAGE_DRIVER` (I-03):
 * - `local` (por defecto): disco en `UPLOAD_DIR`, para desarrollo y CI.
 * - `s3`: bucket privado `S3_BUCKET`. Las credenciales salen de la cadena por
 *   defecto del SDK (en EC2, el rol de la instancia); nunca de variables del
 *   repositorio.
 */
export function createStorageDriver(config: ConfigService): StorageDriver {
  const name = resolveStorageDriverName(config.get<string>('STORAGE_DRIVER'));
  if (name === 'local') {
    return new LocalStorageDriver(config.get<string>('UPLOAD_DIR'));
  }
  const bucket = config.get<string>('S3_BUCKET')?.trim();
  if (!bucket) {
    throw new Error('STORAGE_DRIVER=s3 requiere S3_BUCKET');
  }
  const region = config.get<string>('AWS_REGION')?.trim() || undefined;
  return new S3StorageDriver(new S3Client({ region }), {
    bucket,
    prefix: config.get<string>('S3_PREFIX'),
  });
}

/**
 * Fachada que inyectan `photos`, `storage` y `privacy`. No conoce el destino
 * real: delega en el driver elegido al arrancar.
 */
@Injectable()
export class StorageService implements StorageDriver {
  private readonly driver: StorageDriver;

  constructor(config: ConfigService) {
    this.driver = createStorageDriver(config);
  }

  save(userId: string, file: Express.Multer.File): Promise<StoredFileView> {
    return this.driver.save(userId, file);
  }

  read(userId: string, fileId: string): Promise<ReadFileResult> {
    return this.driver.read(userId, fileId);
  }

  remove(userId: string, fileId: string): Promise<void> {
    return this.driver.remove(userId, fileId);
  }

  stageUserRemoval(userId: string): Promise<StagedUserRemoval> {
    return this.driver.stageUserRemoval(userId);
  }
}
