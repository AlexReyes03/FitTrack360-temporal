import { NotFoundException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import {
  DeleteObjectCommand,
  DeleteObjectsCommand,
  GetObjectCommand,
  HeadObjectCommand,
  ListObjectsV2Command,
  PutObjectCommand,
} from '@aws-sdk/client-s3';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { Readable } from 'node:stream';
import { LocalStorageDriver } from '../../src/storage/local-storage.driver';
import {
  S3StorageDriver,
  type S3Sender,
} from '../../src/storage/s3-storage.driver';
import type { StorageDriver } from '../../src/storage/storage-driver';
import { createStorageDriver } from '../../src/storage/storage.service';

interface StoredObject {
  body: Buffer;
  contentType?: string;
  metadata?: Record<string, string>;
  encryption?: string;
}

/**
 * S3 en memoria: implementa solo los comandos que usa el driver, con los
 * mismos errores que el SDK v3 (`NoSuchKey` en GET y `NotFound` en HEAD).
 */
class FakeS3 {
  readonly objects = new Map<string, StoredObject>();
  readonly commands: string[] = [];
  /** Tamaño de página de ListObjectsV2 (S3 real: 1000). */
  pageSize = 1000;

  constructor(private readonly bucket: string) {}

  send = (command: unknown): Promise<unknown> => {
    this.commands.push((command as object).constructor.name);
    const input = (command as { input: Record<string, unknown> }).input;
    if (input.Bucket !== this.bucket) {
      return Promise.reject(Object.assign(new Error('NoSuchBucket'), {}));
    }
    if (command instanceof PutObjectCommand) {
      this.objects.set(command.input.Key!, {
        body: Buffer.from(command.input.Body as Buffer),
        contentType: command.input.ContentType,
        metadata: command.input.Metadata,
        encryption: command.input.ServerSideEncryption,
      });
      return Promise.resolve({});
    }
    if (command instanceof GetObjectCommand) {
      const object = this.objects.get(command.input.Key!);
      if (!object) return Promise.reject(awsError('NoSuchKey'));
      return Promise.resolve({
        Body: Readable.from(object.body),
        ContentType: object.contentType,
        ContentLength: object.body.length,
        Metadata: object.metadata,
      });
    }
    if (command instanceof HeadObjectCommand) {
      if (!this.objects.has(command.input.Key!)) {
        return Promise.reject(awsError('NotFound'));
      }
      return Promise.resolve({});
    }
    if (command instanceof DeleteObjectCommand) {
      this.objects.delete(command.input.Key!);
      return Promise.resolve({});
    }
    if (command instanceof ListObjectsV2Command) {
      const keys = [...this.objects.keys()]
        .filter((key) => key.startsWith(command.input.Prefix ?? ''))
        .sort();
      const start = Number(command.input.ContinuationToken ?? 0);
      const page = keys.slice(start, start + this.pageSize);
      const next = start + this.pageSize;
      return Promise.resolve({
        Contents: page.map((Key) => ({ Key })),
        IsTruncated: next < keys.length,
        NextContinuationToken: next < keys.length ? String(next) : undefined,
      });
    }
    if (command instanceof DeleteObjectsCommand) {
      for (const { Key } of command.input.Delete?.Objects ?? []) {
        this.objects.delete(Key!);
      }
      return Promise.resolve({ Errors: [] });
    }
    return Promise.reject(new Error('Comando no soportado por el fake'));
  };
}

function awsError(name: string): Error {
  return Object.assign(new Error(name), {
    name,
    $metadata: { httpStatusCode: 404 },
  });
}

function fakeFile(
  content: string,
  originalname = 'foto.jpg',
  mimetype = 'image/jpeg',
): Express.Multer.File {
  const buffer = Buffer.from(content);
  return {
    fieldname: 'file',
    originalname,
    encoding: '7bit',
    mimetype,
    size: buffer.length,
    buffer,
    destination: '',
    filename: '',
    path: '',
    stream: undefined as never,
  };
}

async function readAll(stream: Readable): Promise<string> {
  const chunks: Buffer[] = [];
  for await (const chunk of stream) chunks.push(Buffer.from(chunk as Buffer));
  return Buffer.concat(chunks).toString();
}

const BUCKET = 'fittrack360-files-test';
const USER_A = '6f1c2d3e-0000-4000-8000-00000000000a';
const USER_B = '6f1c2d3e-0000-4000-8000-00000000000b';

/**
 * Contrato común: lo que la API promete del almacenamiento (aislamiento por
 * dueño y 404 sin filtrar existencia) vale igual con disco local y con S3.
 */
describe.each([
  ['local', 'local'],
  ['s3', 's3'],
])('StorageDriver %s: contrato', (_label, kind) => {
  let driver: StorageDriver;
  let directory: string | null = null;

  beforeEach(async () => {
    if (kind === 'local') {
      directory = await mkdtemp(join(tmpdir(), 'fittrack-storage-contract-'));
      driver = new LocalStorageDriver(directory);
    } else {
      driver = new S3StorageDriver(new FakeS3(BUCKET) as S3Sender, {
        bucket: BUCKET,
      });
    }
  });

  afterEach(async () => {
    if (directory) await rm(directory, { recursive: true, force: true });
    directory = null;
  });

  it('guarda y devuelve el archivo al dueño con sus metadatos', async () => {
    const saved = await driver.save(USER_A, fakeFile('hola', 'año.jpg'));
    const result = await driver.read(USER_A, saved.id);
    expect(result.metadata).toEqual({
      id: saved.id,
      originalName: 'año.jpg',
      mimeType: 'image/jpeg',
      size: 4,
    });
    expect(await readAll(result.stream)).toBe('hola');
  });

  it('responde 404 a otro usuario y no le deja borrar', async () => {
    const saved = await driver.save(USER_A, fakeFile('privado'));
    await expect(driver.read(USER_B, saved.id)).rejects.toBeInstanceOf(
      NotFoundException,
    );
    await expect(driver.remove(USER_B, saved.id)).rejects.toBeInstanceOf(
      NotFoundException,
    );
    expect(await readAll((await driver.read(USER_A, saved.id)).stream)).toBe(
      'privado',
    );
  });

  it('responde 404 a ids con forma inválida o inexistentes', async () => {
    await expect(driver.read(USER_A, '../otro')).rejects.toBeInstanceOf(
      NotFoundException,
    );
    await expect(
      driver.read(USER_A, '00000000-0000-4000-8000-000000000000'),
    ).rejects.toBeInstanceOf(NotFoundException);
  });

  it('borra el archivo del dueño', async () => {
    const saved = await driver.save(USER_A, fakeFile('x'));
    await driver.remove(USER_A, saved.id);
    await expect(driver.read(USER_A, saved.id)).rejects.toBeInstanceOf(
      NotFoundException,
    );
  });

  it('la cancelación borra todo del usuario al confirmar y nada de otros', async () => {
    const own = await driver.save(USER_A, fakeFile('a'));
    const other = await driver.save(USER_B, fakeFile('b'));
    const staged = await driver.stageUserRemoval(USER_A);
    await staged.commit();
    await expect(driver.read(USER_A, own.id)).rejects.toBeInstanceOf(
      NotFoundException,
    );
    expect(await readAll((await driver.read(USER_B, other.id)).stream)).toBe(
      'b',
    );
  });

  it('la cancelación revertida conserva los archivos', async () => {
    const own = await driver.save(USER_A, fakeFile('a'));
    const staged = await driver.stageUserRemoval(USER_A);
    await staged.rollback();
    expect(await readAll((await driver.read(USER_A, own.id)).stream)).toBe('a');
  });
});

describe('S3StorageDriver: detalles de S3', () => {
  it('guarda bajo <prefijo>users/<userId>/<id>, cifrado y con el nombre codificado', async () => {
    const s3 = new FakeS3(BUCKET);
    const driver = new S3StorageDriver(s3 as S3Sender, {
      bucket: BUCKET,
      prefix: 'prod',
    });
    const saved = await driver.save(
      USER_A,
      fakeFile('x', 'café.png', 'image/png'),
    );
    const object = s3.objects.get(`prod/users/${USER_A}/${saved.id}`);
    expect(object).toBeDefined();
    expect(object!.encryption).toBe('AES256');
    expect(object!.contentType).toBe('image/png');
    expect(object!.metadata).toEqual({ 'original-name': 'caf%C3%A9.png' });
  });

  it('borra en varias páginas al cancelar una cuenta con muchos archivos', async () => {
    const s3 = new FakeS3(BUCKET);
    s3.pageSize = 2;
    const driver = new S3StorageDriver(s3 as S3Sender, { bucket: BUCKET });
    for (let index = 0; index < 5; index += 1) {
      await driver.save(USER_A, fakeFile(String(index)));
    }
    await (await driver.stageUserRemoval(USER_A)).commit();
    expect(s3.objects.size).toBe(0);
    expect(
      s3.commands.filter((name) => name === 'ListObjectsV2Command').length,
    ).toBe(3);
  });

  it('no consulta S3 si el userId no puede formar una llave segura', async () => {
    const s3 = new FakeS3(BUCKET);
    const driver = new S3StorageDriver(s3 as S3Sender, { bucket: BUCKET });
    await expect(
      driver.read('../users/otro', '00000000-0000-4000-8000-000000000000'),
    ).rejects.toBeInstanceOf(NotFoundException);
    await (await driver.stageUserRemoval('')).commit();
    expect(s3.commands).toEqual([]);
  });

  it('propaga los errores de S3 que no son 404', async () => {
    const driver = new S3StorageDriver(
      {
        send: () =>
          Promise.reject(
            Object.assign(new Error('AccessDenied'), {
              name: 'AccessDenied',
              $metadata: { httpStatusCode: 403 },
            }),
          ),
      } as S3Sender,
      { bucket: BUCKET },
    );
    await expect(
      driver.read(USER_A, '00000000-0000-4000-8000-000000000000'),
    ).rejects.toThrow('AccessDenied');
  });
});

describe('createStorageDriver (STORAGE_DRIVER)', () => {
  it('usa disco local por defecto', () => {
    expect(
      createStorageDriver(new ConfigService({ UPLOAD_DIR: tmpdir() })),
    ).toBeInstanceOf(LocalStorageDriver);
  });

  it('usa S3 con STORAGE_DRIVER=s3 y S3_BUCKET', () => {
    expect(
      createStorageDriver(
        new ConfigService({
          STORAGE_DRIVER: 's3',
          S3_BUCKET: BUCKET,
          AWS_REGION: 'us-east-1',
        }),
      ),
    ).toBeInstanceOf(S3StorageDriver);
  });

  it('falla si falta el bucket', () => {
    expect(() =>
      createStorageDriver(new ConfigService({ STORAGE_DRIVER: 's3' })),
    ).toThrow('STORAGE_DRIVER=s3 requiere S3_BUCKET');
  });
});
