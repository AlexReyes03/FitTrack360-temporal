import { NotificationType } from '@prisma/client';
import request from 'supertest';
import {
  createNotificationsTestingContext,
  type NotificationsTestingContext,
} from './notifications-test-setup';

describe('Notificaciones /api/v1/notifications · Ciclo completo y contrato (NOTIF-BE-05)', () => {
  let ctx: NotificationsTestingContext;
  const url = '/api/v1/notifications';
  const devicesUrl = '/api/v1/notifications/devices';

  beforeAll(async () => {
    ctx = await createNotificationsTestingContext();
  });

  beforeEach(() => {
    ctx.reset();
  });

  afterAll(async () => {
    await ctx.app.close();
  });

  const server = () => ctx.app.getHttpServer();

  function seedBaselineNotifications(): void {
    ctx.store.notifications.push(
      {
        id: 'a1',
        userId: ctx.userA.id,
        type: NotificationType.NEW_LOGIN,
        title: 'Acceso',
        body: 'Nuevo acceso',
        isRead: false,
        readAt: null,
        targetRoute: null,
        metadata: null,
        dedupeKey: null,
        createdAt: new Date('2026-01-03T00:00:00.000Z'),
      },
      {
        id: 'a2',
        userId: ctx.userA.id,
        type: NotificationType.PASSWORD_CHANGED,
        title: 'Clave',
        body: 'Actualizada',
        isRead: true,
        readAt: new Date('2026-01-02T00:00:00.000Z'),
        targetRoute: null,
        metadata: null,
        dedupeKey: null,
        createdAt: new Date('2026-01-02T00:00:00.000Z'),
      },
      {
        id: 'a3',
        userId: ctx.userA.id,
        type: NotificationType.REMINDER,
        title: 'Aviso',
        body: 'Entrena',
        isRead: false,
        readAt: null,
        targetRoute: null,
        metadata: null,
        dedupeKey: null,
        createdAt: new Date('2026-01-01T00:00:00.000Z'),
      },
      {
        id: 'b1',
        userId: ctx.userB.id,
        type: NotificationType.SYSTEM,
        title: 'Privado',
        body: 'Beto',
        isRead: false,
        readAt: null,
        targetRoute: null,
        metadata: null,
        dedupeKey: null,
        createdAt: new Date('2026-01-04T00:00:00.000Z'),
      },
    );
  }

  describe('1. Autenticación, validación y regresión BE-01', () => {
    it('requiere autenticación y valida consultas y cuerpo', async () => {
      seedBaselineNotifications();

      await request(server()).get(url).expect(401);
      await request(server()).get(`${url}/unread-count`).expect(401);
      await request(server()).patch(`${url}/read-all`).expect(401);
      await request(server()).delete(url).expect(401);
      await request(server()).get(`${url}/a1`).expect(401);
      await request(server())
        .patch(`${url}/a1/read`)
        .send({ isRead: true })
        .expect(401);
      await request(server()).delete(`${url}/a1`).expect(401);

      for (const query of [
        'isRead=yes',
        'type=OTHER',
        'page=0',
        'page=1000001',
        'pageSize=101',
        'unexpected=x',
      ]) {
        await request(server())
          .get(`${url}?${query}`)
          .set('Authorization', ctx.userA.bearer)
          .expect(400);
      }
      for (const payload of [
        {},
        { isRead: 'true' },
        { isRead: true, userId: ctx.userB.id },
      ]) {
        await request(server())
          .patch(`${url}/a1/read`)
          .set('Authorization', ctx.userA.bearer)
          .send(payload)
          .expect(400);
      }
    });

    it('pagina y filtra por lectura y tipo sin mezclar usuarios, con tipos del cliente', async () => {
      seedBaselineNotifications();

      const page = await request(server())
        .get(`${url}?page=2&pageSize=1`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(page.body).toMatchObject({
        page: 2,
        pageSize: 1,
        total: 3,
        items: [{ id: 'a2', type: 'password_changed', body: 'Actualizada' }],
      });

      const unread = await request(server())
        .get(`${url}?isRead=false`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(unread.body.items.map((n: { id: string }) => n.id)).toEqual([
        'a1',
        'a3',
      ]);

      const read = await request(server())
        .get(`${url}?isRead=true&type=password_changed`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(read.body.items).toMatchObject([
        { id: 'a2', type: 'password_changed' },
      ]);

      const login = await request(server())
        .get(`${url}?type=new_login`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(login.body.items).toMatchObject([{ id: 'a1', type: 'new_login' }]);

      await request(server())
        .get(devicesUrl)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
    });

    it('actualiza lectura y conteo; limita lecturas y escrituras a su dueño', async () => {
      seedBaselineNotifications();

      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 2 });

      const read = await request(server())
        .patch(`${url}/a1/read`)
        .set('Authorization', ctx.userA.bearer)
        .send({ isRead: true })
        .expect(200);
      expect(read.body).toMatchObject({
        id: 'a1',
        isRead: true,
        readAt: expect.any(String),
      });

      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 1 });

      const unread = await request(server())
        .patch(`${url}/a1/read`)
        .set('Authorization', ctx.userA.bearer)
        .send({ isRead: false })
        .expect(200);
      expect(unread.body).toMatchObject({ isRead: false, readAt: null });

      for (const id of ['b1', 'missing']) {
        await request(server())
          .get(`${url}/${id}`)
          .set('Authorization', ctx.userA.bearer)
          .expect(404);
        await request(server())
          .patch(`${url}/${id}/read`)
          .set('Authorization', ctx.userA.bearer)
          .send({ isRead: true })
          .expect(404);
        await request(server())
          .delete(`${url}/${id}`)
          .set('Authorization', ctx.userA.bearer)
          .expect(404);
      }

      await request(server())
        .delete(`${url}/a1`)
        .set('Authorization', ctx.userA.bearer)
        .expect(204);
      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 1 });
      await request(server())
        .get(`${url}/b1`)
        .set('Authorization', ctx.userB.bearer)
        .expect(200);
    });

    it('marcado y borrado masivos son idempotentes y no afectan al otro usuario', async () => {
      seedBaselineNotifications();

      await request(server())
        .patch(`${url}/read-all`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 2 });
      await request(server())
        .patch(`${url}/read-all`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 0 });
      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userB.bearer)
        .expect(200, { count: 1 });

      await request(server())
        .delete(url)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 3 });
      await request(server())
        .delete(url)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 0 });
      expect(ctx.store.notifications.map((n) => n.id)).toEqual(['b1']);
    });
  });

  describe('2. Ciclo completo E2E con disparadores BE-02, mock FCM BE-04 y DeviceToken BE-03', () => {
    it('recorre alta de dispositivo, disparos BE-02 + push mock, filtros, lectura/no lectura, read-all, delete one/all y revocación', async () => {
      const referenceDay = new Date('2026-11-30T15:00:00.000Z');
      ctx.store.setClock(referenceDay);

      // 1) Estado inicial vacío
      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 0 });

      // 2) Alta de DeviceToken de User A (sin exponer el token crudo)
      const tokenV1 = 'fcm-user-a-pixel8-token-v1';
      const registeredDevice = await request(server())
        .post(devicesUrl)
        .set('Authorization', ctx.userA.bearer)
        .send({
          token: tokenV1,
          platform: 'android',
          label: 'Pixel 8 de Usuario A',
        })
        .expect(200);

      expect(registeredDevice.body).toMatchObject({
        id: expect.any(String),
        platform: 'android',
        label: 'Pixel 8 de Usuario A',
      });
      expect(JSON.stringify(registeredDevice.body)).not.toContain(tokenV1);

      const deviceList = await request(server())
        .get(devicesUrl)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(deviceList.body).toHaveLength(1);
      expect(deviceList.body[0].id).toBe(registeredDevice.body.id);

      // 3) Disparo real BE-02: NEW_LOGIN vía POST /api/v1/auth/session
      //    Con notificationsEnabled=false el aviso de seguridad igualmente despacha push.
      ctx.store.settings.set(ctx.userA.id, { notificationsEnabled: false });
      await request(server())
        .post('/api/v1/auth/session')
        .set('Authorization', ctx.userA.bearer)
        .set('User-Agent', 'FitTrackApp/1.0 (Android 15; Galaxy S25)')
        .set('x-device-label', 'Galaxy S25 Nuevo')
        .expect(200);
      await ctx.flushPushDispatch();

      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 1 });

      expect(ctx.pushMock.sent).toHaveLength(1);
      expect(ctx.pushMock.sent[0]).toMatchObject({
        tokens: [tokenV1],
        data: {
          notificationId: expect.any(String),
          type: 'NEW_LOGIN',
          targetRoute: '/app/perfil',
        },
      });

      // 4) Disparo real BE-02: PASSWORD_CHANGED vía POST /api/v1/auth/password-changed
      await request(server())
        .post('/api/v1/auth/password-changed')
        .set('Authorization', ctx.userA.bearer)
        .expect(204);
      await ctx.flushPushDispatch();

      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 2 });

      expect(ctx.pushMock.sent).toHaveLength(2);
      expect(ctx.pushMock.sent[1]).toMatchObject({
        tokens: [tokenV1],
        data: {
          notificationId: expect.any(String),
          type: 'PASSWORD_CHANGED',
          targetRoute: '/app/perfil',
        },
      });

      // 5) Disparo real BE-02: recordatorios diarios con gate P3
      //    Con notificationsEnabled=false no genera recordatorios ni llama al mock FCM.
      const skippedReminders = await ctx.reminders.runDailyRemindersForUser(
        ctx.userA.id,
        referenceDay,
      );
      await ctx.flushPushDispatch();
      expect(skippedReminders).toEqual([]);
      expect(ctx.pushMock.sent).toHaveLength(2);

      //    Activando P3 y registrando un workout hoy -> dispara solo meals y biometrics.
      ctx.store.settings.set(ctx.userA.id, { notificationsEnabled: true });
      ctx.store.workouts.push({ userId: ctx.userA.id, at: referenceDay });
      const createdReminders = await ctx.reminders.runDailyRemindersForUser(
        ctx.userA.id,
        referenceDay,
      );
      await ctx.flushPushDispatch();

      expect(createdReminders).toEqual(['meals', 'biometrics']);
      expect(ctx.pushMock.sent).toHaveLength(4);
      expect(ctx.pushMock.sent[2].data).toMatchObject({
        type: 'REMINDER',
        targetRoute: '/app/nutricion',
      });
      expect(ctx.pushMock.sent[3].data).toMatchObject({
        type: 'REMINDER',
        targetRoute: '/app/progreso',
      });

      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 4 });

      // 6) Listado paginado y filtros combinados (isRead, type, page, pageSize)
      const page1 = await request(server())
        .get(`${url}?page=1&pageSize=2`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(page1.body).toMatchObject({
        total: 4,
        page: 1,
        pageSize: 2,
      });
      expect(page1.body.items).toHaveLength(2);
      expect(
        page1.body.items.map((item: { type: string }) => item.type),
      ).toEqual(['reminder', 'reminder']);

      const page2 = await request(server())
        .get(`${url}?page=2&pageSize=2`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(page2.body).toMatchObject({
        total: 4,
        page: 2,
        pageSize: 2,
      });
      expect(
        page2.body.items.map((item: { type: string }) => item.type),
      ).toEqual(['password_changed', 'new_login']);

      const loginFiltered = await request(server())
        .get(`${url}?type=new_login&isRead=false`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(loginFiltered.body.total).toBe(1);
      const loginNotifId: string = loginFiltered.body.items[0].id;

      // 7) Cambio de isRead: true -> verifica conteo y filtro -> false -> revierte
      const markedRead = await request(server())
        .patch(`${url}/${loginNotifId}/read`)
        .set('Authorization', ctx.userA.bearer)
        .send({ isRead: true })
        .expect(200);
      expect(markedRead.body).toMatchObject({
        id: loginNotifId,
        isRead: true,
        readAt: expect.any(String),
      });

      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 3 });

      const onlyRead = await request(server())
        .get(`${url}?isRead=true`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(onlyRead.body.total).toBe(1);
      expect(onlyRead.body.items[0].id).toBe(loginNotifId);

      const markedUnread = await request(server())
        .patch(`${url}/${loginNotifId}/read`)
        .set('Authorization', ctx.userA.bearer)
        .send({ isRead: false })
        .expect(200);
      expect(markedUnread.body).toMatchObject({
        id: loginNotifId,
        isRead: false,
        readAt: null,
      });

      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 4 });

      // 8) Marcar todas como leídas (read-all)
      await request(server())
        .patch(`${url}/read-all`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 4 });

      await request(server())
        .get(`${url}/unread-count`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 0 });

      const unreadAfterReadAll = await request(server())
        .get(`${url}?isRead=false`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(unreadAfterReadAll.body).toMatchObject({ total: 0, items: [] });

      // 9) Borrado individual (delete one) y masivo (delete all)
      await request(server())
        .delete(`${url}/${loginNotifId}`)
        .set('Authorization', ctx.userA.bearer)
        .expect(204);

      await request(server())
        .get(`${url}/${loginNotifId}`)
        .set('Authorization', ctx.userA.bearer)
        .expect(404);

      await request(server())
        .delete(url)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, { count: 3 });

      const emptyPage = await request(server())
        .get(url)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(emptyPage.body).toMatchObject({ total: 0, items: [] });

      // 10) Rotación y revocación de DeviceToken (por body y por :id)
      const tokenV2 = 'fcm-user-a-pixel8-token-v2';
      const rotated = await request(server())
        .post(devicesUrl)
        .set('Authorization', ctx.userA.bearer)
        .send({
          token: tokenV2,
          platform: 'android',
          label: 'Pixel 8 Rotado',
          previousToken: tokenV1,
        })
        .expect(200);
      expect(rotated.body.id).not.toBe(registeredDevice.body.id);

      await request(server())
        .post(`${devicesUrl}/revoke`)
        .set('Authorization', ctx.userA.bearer)
        .send({ token: tokenV2 })
        .expect(204);

      await request(server())
        .get(devicesUrl)
        .set('Authorization', ctx.userA.bearer)
        .expect(200, []);

      // Registrar y revocar por :id
      const tokenV3 = 'fcm-user-a-iphone-token-v3';
      const secondDevice = await request(server())
        .post(devicesUrl)
        .set('Authorization', ctx.userA.bearer)
        .send({ token: tokenV3, platform: 'ios', label: 'iPhone 16' })
        .expect(200);

      await request(server())
        .delete(`${devicesUrl}/${secondDevice.body.id}`)
        .set('Authorization', ctx.userA.bearer)
        .expect(204);

      await request(server())
        .get(`${devicesUrl}/${secondDevice.body.id}`)
        .set('Authorization', ctx.userA.bearer)
        .expect(404);

      // Sin tokens activos, un nuevo evento BE-02 no dispara llamadas a FCM
      const sentBefore = ctx.pushMock.sent.length;
      await request(server())
        .post('/api/v1/auth/password-changed')
        .set('Authorization', ctx.userA.bearer)
        .expect(204);
      await ctx.flushPushDispatch();
      expect(ctx.pushMock.sent).toHaveLength(sentBefore);
    });
  });

  describe('3. Contrato OpenAPI / Swagger en /api/docs-json (NOTIF-BE-05.1)', () => {
    it('documenta todos los paths reales, query params, DTOs y códigos 400/401/404', async () => {
      const response = await request(server())
        .get('/api/docs-json')
        .expect(200);

      const paths = response.body.paths as Record<
        string,
        Record<
          string,
          {
            tags?: string[];
            summary?: string;
            parameters?: Array<{ name: string; in: string }>;
            responses?: Record<string, unknown>;
          }
        >
      >;

      // In-app endpoints
      expect(paths['/api/v1/notifications']?.get?.tags).toContain(
        'notifications',
      );
      expect(
        paths['/api/v1/notifications']?.get?.parameters?.map((p) => p.name),
      ).toEqual(expect.arrayContaining(['isRead', 'type', 'page', 'pageSize']));
      expect(paths['/api/v1/notifications']?.get?.responses).toMatchObject({
        '200': expect.any(Object),
        '400': expect.any(Object),
        '401': expect.any(Object),
      });

      expect(paths['/api/v1/notifications']?.delete?.responses).toMatchObject({
        '200': expect.any(Object),
        '401': expect.any(Object),
      });

      expect(
        paths['/api/v1/notifications/unread-count']?.get?.responses,
      ).toMatchObject({
        '200': expect.any(Object),
        '401': expect.any(Object),
      });

      expect(
        paths['/api/v1/notifications/read-all']?.patch?.responses,
      ).toMatchObject({
        '200': expect.any(Object),
        '401': expect.any(Object),
      });

      expect(paths['/api/v1/notifications/{id}']?.get?.responses).toMatchObject(
        {
          '200': expect.any(Object),
          '401': expect.any(Object),
          '404': expect.any(Object),
        },
      );

      expect(
        paths['/api/v1/notifications/{id}/read']?.patch?.responses,
      ).toMatchObject({
        '200': expect.any(Object),
        '400': expect.any(Object),
        '401': expect.any(Object),
        '404': expect.any(Object),
      });

      expect(
        paths['/api/v1/notifications/{id}']?.delete?.responses,
      ).toMatchObject({
        '204': expect.any(Object),
        '401': expect.any(Object),
        '404': expect.any(Object),
      });

      // Device token endpoints
      expect(
        paths['/api/v1/notifications/devices']?.post?.responses,
      ).toMatchObject({
        '200': expect.any(Object),
        '400': expect.any(Object),
        '401': expect.any(Object),
      });
      expect(
        paths['/api/v1/notifications/devices']?.get?.responses,
      ).toMatchObject({
        '200': expect.any(Object),
        '401': expect.any(Object),
      });
      expect(
        paths['/api/v1/notifications/devices/revoke']?.post?.responses,
      ).toMatchObject({
        '204': expect.any(Object),
        '400': expect.any(Object),
        '401': expect.any(Object),
      });
      expect(
        paths['/api/v1/notifications/devices/{id}']?.get?.responses,
      ).toMatchObject({
        '200': expect.any(Object),
        '401': expect.any(Object),
        '404': expect.any(Object),
      });
      expect(
        paths['/api/v1/notifications/devices/{id}']?.delete?.responses,
      ).toMatchObject({
        '204': expect.any(Object),
        '401': expect.any(Object),
        '404': expect.any(Object),
      });

      // DTO schemas
      const schemas = response.body.components.schemas as Record<
        string,
        { properties?: Record<string, unknown> }
      >;
      expect(schemas.NotificationResponseDto?.properties).toBeDefined();
      expect(schemas.NotificationPageDto?.properties).toBeDefined();
      expect(schemas.NotificationCountDto?.properties).toBeDefined();
      expect(schemas.UpdateNotificationReadDto?.properties).toBeDefined();
      expect(schemas.RegisterDeviceTokenDto?.properties).toBeDefined();
      expect(schemas.RevokeDeviceTokenDto?.properties).toBeDefined();
      expect(schemas.DeviceTokenResponseDto?.properties).toBeDefined();
      expect(
        Object.keys(schemas.DeviceTokenResponseDto?.properties ?? {}),
      ).not.toContain('token');
    });
  });
});
