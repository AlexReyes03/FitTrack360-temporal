import { NotFoundException } from '@nestjs/common';
import {
  DeleteObjectCommand,
  DeleteObjectsCommand,
  GetObjectCommand,
  HeadObjectCommand,
  ListObjectsV2Command,
  PutObjectCommand,
  type S3Client,
} from '@aws-sdk/client-s3';
import { randomUUID } from 'node:crypto';
import { Readable } from 'node:stream';
import {
  FILE_ID_PATTERN,
  type ReadFileResult,
  type StagedUserRemoval,
  type StorageDriver,
  type StoredFileView,
} from './storage-driver';

/** Lo único que el driver usa del cliente: `send`. Permite un fake en pruebas. */
export type S3Sender = Pick<S3Client, 'send'>;

export interface S3StorageOptions {
  bucket: string;
  /** Prefijo opcional dentro del bucket (p. ej. `prod/`). */
  prefix?: string;
}

/** Ids de usuario que se aceptan como segmento de la llave. */
const USER_ID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;
const ORIGINAL_NAME_META = 'original-name';
const DELETE_BATCH_SIZE = 1000;

function normalizePrefix(prefix: string | undefined): string {
  const trimmed = (prefix ?? '').trim().replace(/^\/+/, '');
  if (trimmed === '') return '';
  return trimmed.endsWith('/') ? trimmed : `${trimmed}/`;
}

/** `NoSuchKey` (GET) o `NotFound` (HEAD): el SDK v3 los reporta así o con 404. */
function isNotFound(error: unknown): boolean {
  const candidate = error as {
    name?: string;
    $metadata?: { httpStatusCode?: number };
  };
  return (
    candidate?.name === 'NoSuchKey' ||
    candidate?.name === 'NotFound' ||
    candidate?.$metadata?.httpStatusCode === 404
  );
}

function notFound(): NotFoundException {
  return new NotFoundException('Archivo no encontrado');
}

/**
 * Driver S3 (NUBE-01, I-03). El bucket es privado (Block Public Access y
 * cifrado SSE-S3): el teléfono nunca recibe una URL del bucket, todo pasa por
 * la API con `JwtAuthGuard`. Cada objeto vive en
 * `<prefijo>users/<userId>/<fileId>`, así que un `userId` distinto no arma la
 * misma llave y recibe 404, igual que el driver local.
 */
export class S3StorageDriver implements StorageDriver {
  private readonly bucket: string;
  private readonly prefix: string;

  constructor(
    private readonly client: S3Sender,
    options: S3StorageOptions,
  ) {
    this.bucket = options.bucket;
    this.prefix = normalizePrefix(options.prefix);
  }

  async save(
    userId: string,
    file: Express.Multer.File,
  ): Promise<StoredFileView> {
    if (!USER_ID_PATTERN.test(userId)) {
      throw new Error('userId no válido para el almacenamiento');
    }
    const id = randomUUID();
    const view: StoredFileView = {
      id,
      originalName: file.originalname,
      mimeType: file.mimetype || 'application/octet-stream',
      size: file.size,
    };
    await this.client.send(
      new PutObjectCommand({
        Bucket: this.bucket,
        Key: this.key(userId, id),
        Body: file.buffer,
        ContentType: view.mimeType,
        ContentLength: file.buffer.length,
        ServerSideEncryption: 'AES256',
        // Los metadatos de S3 solo admiten ASCII: el nombre va codificado.
        Metadata: {
          [ORIGINAL_NAME_META]: encodeURIComponent(view.originalName),
        },
      }),
    );
    return view;
  }

  async read(userId: string, fileId: string): Promise<ReadFileResult> {
    const key = this.ownedKey(userId, fileId);
    let response;
    try {
      response = await this.client.send(
        new GetObjectCommand({ Bucket: this.bucket, Key: key }),
      );
    } catch (error) {
      if (isNotFound(error)) throw notFound();
      throw error;
    }
    if (!(response.Body instanceof Readable)) {
      throw new Error('S3 no devolvió un stream legible');
    }
    return {
      metadata: {
        id: fileId,
        originalName: decodeName(response.Metadata?.[ORIGINAL_NAME_META]),
        mimeType: response.ContentType || 'application/octet-stream',
        size: response.ContentLength ?? 0,
      },
      stream: response.Body,
    };
  }

  async remove(userId: string, fileId: string): Promise<void> {
    const key = this.ownedKey(userId, fileId);
    // DELETE de S3 es idempotente: se consulta antes para responder 404 a un
    // id inexistente o ajeno, igual que el driver local.
    try {
      await this.client.send(
        new HeadObjectCommand({ Bucket: this.bucket, Key: key }),
      );
    } catch (error) {
      if (isNotFound(error)) throw notFound();
      throw error;
    }
    await this.client.send(
      new DeleteObjectCommand({ Bucket: this.bucket, Key: key }),
    );
  }

  /**
   * S3 no puede renombrar un prefijo, así que no hay nada que preparar: los
   * objetos se quedan hasta `commit` (que borra todo `users/<userId>/`, incluso
   * lo subido mientras tanto) y `rollback` no tiene que deshacer nada.
   */
  stageUserRemoval(userId: string): Promise<StagedUserRemoval> {
    if (!USER_ID_PATTERN.test(userId)) {
      return Promise.resolve({
        commit: async () => {},
        rollback: async () => {},
      });
    }
    return Promise.resolve({
      commit: () => this.removePrefix(this.userPrefix(userId)),
      rollback: async () => {},
    });
  }

  /**
   * Primero lista todas las llaves y luego borra: así borrar no altera la
   * paginación del listado.
   */
  private async removePrefix(prefix: string): Promise<void> {
    const keys: string[] = [];
    let continuationToken: string | undefined;
    do {
      const page = await this.client.send(
        new ListObjectsV2Command({
          Bucket: this.bucket,
          Prefix: prefix,
          ContinuationToken: continuationToken,
        }),
      );
      for (const object of page.Contents ?? []) {
        if (typeof object.Key === 'string') keys.push(object.Key);
      }
      continuationToken = page.IsTruncated
        ? page.NextContinuationToken
        : undefined;
    } while (continuationToken);

    for (let start = 0; start < keys.length; start += DELETE_BATCH_SIZE) {
      const batch = keys.slice(start, start + DELETE_BATCH_SIZE);
      const result = await this.client.send(
        new DeleteObjectsCommand({
          Bucket: this.bucket,
          Delete: { Objects: batch.map((Key) => ({ Key })), Quiet: true },
        }),
      );
      if (result.Errors && result.Errors.length > 0) {
        throw new Error(
          `S3 no borró ${result.Errors.length} objeto(s) del usuario`,
        );
      }
    }
  }

  private userPrefix(userId: string): string {
    return `${this.prefix}users/${userId}/`;
  }

  private key(userId: string, fileId: string): string {
    return `${this.userPrefix(userId)}${fileId}`;
  }

  /** Llave del archivo o 404 si el id o el usuario no tienen forma válida. */
  private ownedKey(userId: string, fileId: string): string {
    if (!FILE_ID_PATTERN.test(fileId) || !USER_ID_PATTERN.test(userId)) {
      throw notFound();
    }
    return this.key(userId, fileId);
  }
}

function decodeName(raw: string | undefined): string {
  if (!raw) return 'archivo';
  try {
    return decodeURIComponent(raw);
  } catch {
    return 'archivo';
  }
}
