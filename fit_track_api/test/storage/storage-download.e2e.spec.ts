import { jest } from '@jest/globals';
import { INestApplication } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import request from 'supertest';
import { App } from 'supertest/types';
import { APP_HTTP_OPTIONS, configureApp } from '../../src/app.setup';
import {
  FIREBASE_TOKEN_VERIFIER,
  MOCK_ID_TOKEN_PREFIX,
  MockFirebaseTokenVerifier,
} from '../../src/auth/firebase-token.verifier';
import { PrismaService } from '../../src/prisma/prisma.service';

jest.unstable_mockModule('firebase-admin/auth', () => ({ getAuth: jest.fn() }));

const USER = {
  id: '00000000-0000-4000-8000-0000000000c1',
  firebaseUid: 'uid-storage',
  email: 'storage@fittrack.test',
  username: 'usuario_storage',
};
const TOKEN = `${MOCK_ID_TOKEN_PREFIX}${USER.firebaseUid}:${USER.email}`;

type UserWhere = { firebaseUid?: string; email?: string; username?: string };

const fakePrisma = {
  user: {
    findUnique: ({ where }: { where: UserWhere }) =>
      Promise.resolve(
        where.firebaseUid === USER.firebaseUid ||
          where.email === USER.email ||
          where.username === USER.username
          ? USER
          : null,
      ),
  },
};

const HTML = '<!doctype html><script>alert(document.domain)</script>';

describe('Descargas de /storage/files (AUD-19)', () => {
  let app: INestApplication<App>;
  let uploadDir: string;

  beforeAll(async () => {
    uploadDir = await mkdtemp(join(tmpdir(), 'ft360-storage-'));

    // Import dinámico tras el mock de firebase-admin (mismo patrón que
    // rate-limit.e2e).
    const storagePath: string = '../../src/storage/storage.module';
    const { StorageModule } = (await import(
      storagePath
    )) as typeof import('../../src/storage/storage.module');

    const moduleRef = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({
          isGlobal: true,
          ignoreEnvFile: true,
          load: [
            () => ({
              FIREBASE_AUTH_MODE: 'mock',
              FIREBASE_MESSAGING_MODE: 'disabled',
              UPLOAD_DIR: uploadDir,
            }),
          ],
        }),
        StorageModule,
      ],
    })
      .overrideProvider(PrismaService)
      .useValue(fakePrisma)
      .overrideProvider(FIREBASE_TOKEN_VERIFIER)
      .useValue(new MockFirebaseTokenVerifier())
      .compile();

    app =
      moduleRef.createNestApplication<INestApplication<App>>(APP_HTTP_OPTIONS);
    configureApp(app);
    await app.init();
  });

  afterAll(async () => {
    await app.close();
    await rm(uploadDir, { recursive: true, force: true });
  });

  async function upload(
    content: string | Buffer,
    filename: string,
    contentType: string,
  ): Promise<string> {
    const response = await request(app.getHttpServer())
      .post('/api/v1/storage/files')
      .set('Authorization', `Bearer ${TOKEN}`)
      .attach('file', Buffer.from(content), { filename, contentType })
      .expect(201);
    return (response.body as { id: string }).id;
  }

  const download = (id: string) =>
    request(app.getHttpServer())
      .get(`/api/v1/storage/files/${id}`)
      .set('Authorization', `Bearer ${TOKEN}`)
      .buffer(true)
      .parse((res, callback) => {
        const chunks: Buffer[] = [];
        res.on('data', (chunk: Buffer) => chunks.push(chunk));
        res.on('end', () => callback(null, Buffer.concat(chunks)));
      })
      .expect(200);

  it('no sirve un text/html subido como HTML renderizable', async () => {
    const id = await upload(HTML, 'pagina.html', 'text/html');

    const response = await download(id);

    expect(response.headers['content-type']).toBe('application/octet-stream');
    expect(response.headers['content-type']).not.toMatch(/html/);
    expect(response.headers['content-disposition']).toBe(
      'attachment; filename="pagina.html"',
    );
    expect(response.headers['x-content-type-options']).toBe('nosniff');
    expect(response.headers['content-security-policy']).toBe(
      "default-src 'none'; sandbox",
    );
    // El contenido llega intacto: solo cambia cómo se entrega.
    expect((response.body as Buffer).toString('utf8')).toBe(HTML);
  });

  it('tampoco sirve un SVG como imagen renderizable', async () => {
    const id = await upload(
      '<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>',
      'icono.svg',
      'image/svg+xml',
    );

    const response = await download(id);

    expect(response.headers['content-type']).toBe('application/octet-stream');
    expect(response.headers['content-disposition']).toMatch(/^attachment;/);
  });

  it('conserva el tipo de una imagen y codifica nombres no ASCII', async () => {
    const png = Buffer.from('89504e470d0a1a0a', 'hex');
    const id = await upload(png, 'Progreso año.png', 'image/png');

    const response = await download(id);

    expect(response.headers['content-type']).toBe('image/png');
    expect(response.headers['content-disposition']).toBe(
      `attachment; filename="Progreso ano.png"; filename*=UTF-8''Progreso%20a%C3%B1o.png`,
    );
    expect(response.headers['x-content-type-options']).toBe('nosniff');
    expect(Buffer.compare(response.body as Buffer, png)).toBe(0);
  });
});
