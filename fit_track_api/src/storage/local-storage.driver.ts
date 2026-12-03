import { NotFoundException } from '@nestjs/common';
import { createReadStream } from 'node:fs';
import { mkdir, readFile, rename, rm, writeFile } from 'node:fs/promises';
import { extname, join, resolve } from 'node:path';
import { randomUUID } from 'node:crypto';
import {
  FILE_ID_PATTERN,
  type ReadFileResult,
  type StagedUserRemoval,
  type StorageDriver,
  type StoredFileView,
} from './storage-driver';

interface FileMetadata {
  id: string;
  originalName: string;
  mimeType: string;
  size: number;
  extension: string;
}

function safeExtension(originalName: string): string {
  const extension = extname(originalName).toLowerCase();
  return /^\.[a-z0-9]{1,10}$/.test(extension) ? extension : '';
}

/**
 * Driver local de almacenamiento (desarrollo y pruebas). Cada archivo vive
 * bajo `UPLOAD_DIR/<userId>/`, de modo que un userId distinto al dueño no
 * puede resolver la ruta y recibe 404 sin filtrar la existencia del recurso.
 */
export class LocalStorageDriver implements StorageDriver {
  private readonly root: string;

  constructor(uploadDir: string | undefined) {
    this.root = resolve(uploadDir || join(process.cwd(), 'uploads'));
  }

  async save(
    userId: string,
    file: Express.Multer.File,
  ): Promise<StoredFileView> {
    const id = randomUUID();
    const extension = safeExtension(file.originalname);
    const directory = join(this.root, userId);
    await mkdir(directory, { recursive: true });

    const metadata: FileMetadata = {
      id,
      originalName: file.originalname,
      mimeType: file.mimetype || 'application/octet-stream',
      size: file.size,
      extension,
    };
    await writeFile(join(directory, `${id}${extension}`), file.buffer);
    await writeFile(
      join(directory, `${id}.meta.json`),
      JSON.stringify(metadata),
    );

    return this.toView(metadata);
  }

  async read(userId: string, fileId: string): Promise<ReadFileResult> {
    const metadata = await this.readMetadata(userId, fileId);
    return {
      metadata: this.toView(metadata),
      stream: createReadStream(
        join(this.root, userId, `${fileId}${metadata.extension}`),
      ),
    };
  }

  async remove(userId: string, fileId: string): Promise<void> {
    const metadata = await this.readMetadata(userId, fileId);
    const directory = join(this.root, userId);
    await rm(join(directory, `${fileId}${metadata.extension}`), {
      force: true,
    });
    await rm(join(directory, `${fileId}.meta.json`), { force: true });
  }

  async stageUserRemoval(userId: string): Promise<StagedUserRemoval> {
    const original = join(this.root, userId);
    const staged = join(this.root, `.deleting-${randomUUID()}`);
    try {
      await rename(original, staged);
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== 'ENOENT') throw error;
      return { commit: async () => {}, rollback: async () => {} };
    }
    return {
      commit: async () => {
        await rm(staged, { recursive: true, force: true });
      },
      rollback: async () => {
        await rename(staged, original);
      },
    };
  }

  private async readMetadata(
    userId: string,
    fileId: string,
  ): Promise<FileMetadata> {
    if (!FILE_ID_PATTERN.test(fileId)) {
      throw new NotFoundException('Archivo no encontrado');
    }

    try {
      const raw = await readFile(
        join(this.root, userId, `${fileId}.meta.json`),
        'utf8',
      );
      return JSON.parse(raw) as FileMetadata;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') {
        throw new NotFoundException('Archivo no encontrado');
      }
      throw error;
    }
  }

  private toView(metadata: FileMetadata): StoredFileView {
    return {
      id: metadata.id,
      originalName: metadata.originalName,
      mimeType: metadata.mimeType,
      size: metadata.size,
    };
  }
}
