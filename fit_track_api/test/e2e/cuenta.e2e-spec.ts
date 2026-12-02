import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import request from 'supertest';
import { App } from 'supertest/types';
import { AppModule } from '../../src/app.module';
import { APP_HTTP_OPTIONS, configureApp } from '../../src/app.setup';
import { PrismaService } from '../../src/prisma/prisma.service';

/**
 * AUD-16 · e2e con la app completa (AppModule) contra un Postgres real con
 * las migraciones aplicadas. Requiere DATABASE_URL y FIREBASE_AUTH_MODE=mock;
 * en CI los pone el job «Backend e2e (fit_track_api)».
 */
describe('Cuenta de punta a punta con Postgres real (AUD-16)', () => {
  const runId = `${Date.now()}${Math.floor(Math.random() * 1e6)}`;
  const firebaseUid = `fbuid${runId}x`;
  const email = `e2e-${runId}@example.test`;
  const token = `Bearer mock:${firebaseUid}:${email}`;
  const registration = {
    username: `e2e${runId}`.slice(0, 20),
    displayName: 'Prueba e2e',
    privacyConsent: true,
    privacyNoticeVersion: '2',
  };

  let app: INestApplication<App>;
  let prisma: PrismaService;
  let uploadDir: string;
  let previousUploadDir: string | undefined;

  beforeAll(async () => {
    expect(process.env.FIREBASE_AUTH_MODE).toBe('mock');
    uploadDir = await mkdtemp(join(tmpdir(), 'fittrack-e2e-'));
    previousUploadDir = process.env.UPLOAD_DIR;
    process.env.UPLOAD_DIR = uploadDir;

    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    app =
      moduleRef.createNestApplication<INestApplication<App>>(APP_HTTP_OPTIONS);
    configureApp(app);
    await app.init();
    prisma = app.get(PrismaService);
  });

  afterAll(async () => {
    await prisma?.user.deleteMany({ where: { firebaseUid } });
    await prisma?.pendingIdentityDeletion.deleteMany({
      where: { firebaseUid },
    });
    await app?.close();
    if (previousUploadDir === undefined) delete process.env.UPLOAD_DIR;
    else process.env.UPLOAD_DIR = previousUploadDir;
    await rm(uploadDir, { recursive: true, force: true });
  });

  const http = () => request(app.getHttpServer());

  it('health confirma la conexión real con la base de datos', async () => {
    const response = await http().get('/api/v1/health').expect(200);
    expect(response.body).toEqual({ status: 'ok', db: 'up' });
  });

  it.each([
    ['sin header', undefined],
    ['esquema Basic', 'Basic dXNlcjpwYXNz'],
    ['Bearer sin token', 'Bearer '],
  ])('rechaza /users/me %s con 401', async (_caso, authorization) => {
    const req = http().get('/api/v1/users/me');
    if (authorization !== undefined) req.set('Authorization', authorization);
    await req.expect(401);
  });

  it('un token válido sin perfil en Postgres responde 401', async () => {
    await http()
      .get('/api/v1/users/me')
      .set('Authorization', token)
      .expect(401);
  });

  it('registra, consulta y exporta sin secretos de autenticación', async () => {
    await http()
      .post('/api/v1/auth/register')
      .set('Authorization', token)
      .send(registration)
      .expect(201);

    const stored = await prisma.user.findUnique({ where: { firebaseUid } });
    expect(stored?.email).toBe(email);

    const me = await http()
      .get('/api/v1/users/me')
      .set('Authorization', token)
      .expect(200);
    expect(me.body).toMatchObject({ email, username: registration.username });

    const exported = await http()
      .get('/api/v1/users/me/export')
      .set('Authorization', token)
      .expect(200);
    expect(exported.body.data).toMatchObject({
      id: stored?.id,
      email,
      username: registration.username,
    });
    // El UID sí está en Postgres; la exportación no debe filtrarlo.
    const body = JSON.stringify(exported.body);
    expect(body).not.toContain(firebaseUid);
    expect(body).not.toContain('firebaseUid');
    expect(body).not.toContain('passwordHash');
  });

  it('elimina la cuenta y el token deja de ser válido', async () => {
    await http()
      .delete('/api/v1/users/me')
      .set('Authorization', token)
      .expect(204);

    expect(await prisma.user.count({ where: { firebaseUid } })).toBe(0);
    await http()
      .get('/api/v1/users/me')
      .set('Authorization', token)
      .expect(401);
  });
});
