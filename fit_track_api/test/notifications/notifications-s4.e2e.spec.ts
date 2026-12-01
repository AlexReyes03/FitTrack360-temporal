import request from 'supertest';
import {
  createNotificationsTestingContext,
  type NotificationsTestingContext,
} from './notifications-test-setup';

describe('Notificaciones · Matriz de aislamiento S4 User A vs User B (NOTIF-BE-05)', () => {
  let ctx: NotificationsTestingContext;
  const url = '/api/v1/notifications';
  const devicesUrl = '/api/v1/notifications/devices';

  let userANotifIds: string[];
  let userADeviceId: string;
  const userAFcmToken = 'fcm-user-a-private-s4-token';
  const userBFcmToken = 'fcm-user-b-private-s4-token';

  beforeAll(async () => {
    ctx = await createNotificationsTestingContext();
  });

  beforeEach(async () => {
    ctx.reset();
    ctx.store.setClock(new Date('2026-11-30T16:00:00.000Z'));

    // Registrar dispositivos independientes para User A y User B
    const deviceA = await request(ctx.app.getHttpServer())
      .post(devicesUrl)
      .set('Authorization', ctx.userA.bearer)
      .send({
        token: userAFcmToken,
        platform: 'android',
        label: 'Pixel 8 de User A',
      })
      .expect(200);
    userADeviceId = deviceA.body.id;

    await request(ctx.app.getHttpServer())
      .post(devicesUrl)
      .set('Authorization', ctx.userB.bearer)
      .send({
        token: userBFcmToken,
        platform: 'ios',
        label: 'iPhone de User B',
      })
      .expect(200);

    // Generar notificaciones reales para User A vía disparadores BE-02
    await request(ctx.app.getHttpServer())
      .post('/api/v1/auth/session')
      .set('Authorization', ctx.userA.bearer)
      .set('x-device-label', 'Dispositivo Nuevo A')
      .expect(200);

    await request(ctx.app.getHttpServer())
      .post('/api/v1/auth/password-changed')
      .set('Authorization', ctx.userA.bearer)
      .expect(204);

    await ctx.flushPushDispatch();

    const listA = await request(ctx.app.getHttpServer())
      .get(url)
      .set('Authorization', ctx.userA.bearer)
      .expect(200);
    userANotifIds = (listA.body.items as Array<{ id: string }>).map(
      (item) => item.id,
    );
    expect(userANotifIds).toHaveLength(2);
  });

  afterAll(async () => {
    await ctx.app.close();
  });

  const server = () => ctx.app.getHttpServer();

  it('User B recibe 404 Not Found (nunca 403 ni 200) al leer, hacer PATCH o DELETE sobre una notificación de User A', async () => {
    const targetNotifId = userANotifIds[0];

    const getRes = await request(server())
      .get(`${url}/${targetNotifId}`)
      .set('Authorization', ctx.userB.bearer);
    expect(getRes.status).toBe(404);
    expect(getRes.status).not.toBe(403);
    expect(getRes.status).not.toBe(200);
    expect(getRes.body.code).toBe('NOT_FOUND');

    for (const isRead of [true, false]) {
      const patchRes = await request(server())
        .patch(`${url}/${targetNotifId}/read`)
        .set('Authorization', ctx.userB.bearer)
        .send({ isRead });
      expect(patchRes.status).toBe(404);
      expect(patchRes.status).not.toBe(403);
      expect(patchRes.status).not.toBe(200);
      expect(patchRes.body.code).toBe('NOT_FOUND');
    }

    const deleteRes = await request(server())
      .delete(`${url}/${targetNotifId}`)
      .set('Authorization', ctx.userB.bearer);
    expect(deleteRes.status).toBe(404);
    expect(deleteRes.status).not.toBe(403);
    expect(deleteRes.status).not.toBe(200);
    expect(deleteRes.body.code).toBe('NOT_FOUND');

    // Estado posterior de User A permanece intacto
    const checkA = await request(server())
      .get(`${url}/${targetNotifId}`)
      .set('Authorization', ctx.userA.bearer)
      .expect(200);
    expect(checkA.body).toMatchObject({
      id: targetNotifId,
      isRead: false,
      readAt: null,
    });

    await request(server())
      .get(`${url}/unread-count`)
      .set('Authorization', ctx.userA.bearer)
      .expect(200, { count: 2 });
  });

  it('User B recibe 404 Not Found (nunca 403 ni 200) al consultar o borrar un DeviceToken de User A y /revoke ajeno no lo afecta', async () => {
    const getDeviceRes = await request(server())
      .get(`${devicesUrl}/${userADeviceId}`)
      .set('Authorization', ctx.userB.bearer);
    expect(getDeviceRes.status).toBe(404);
    expect(getDeviceRes.status).not.toBe(403);
    expect(getDeviceRes.status).not.toBe(200);
    expect(getDeviceRes.body.code).toBe('NOT_FOUND');

    const deleteDeviceRes = await request(server())
      .delete(`${devicesUrl}/${userADeviceId}`)
      .set('Authorization', ctx.userB.bearer);
    expect(deleteDeviceRes.status).toBe(404);
    expect(deleteDeviceRes.status).not.toBe(403);
    expect(deleteDeviceRes.status).not.toBe(200);
    expect(deleteDeviceRes.body.code).toBe('NOT_FOUND');

    // Revocar por valor el token de User A actuando como User B es idempotente (204) pero no toca la fila de User A
    await request(server())
      .post(`${devicesUrl}/revoke`)
      .set('Authorization', ctx.userB.bearer)
      .send({ token: userAFcmToken })
      .expect(204);

    // User A conserva su dispositivo intacto
    const deviceAAfter = await request(server())
      .get(`${devicesUrl}/${userADeviceId}`)
      .set('Authorization', ctx.userA.bearer)
      .expect(200);
    expect(deviceAAfter.body).toMatchObject({
      id: userADeviceId,
      platform: 'android',
      label: 'Pixel 8 de User A',
    });

    const devicesListB = await request(server())
      .get(devicesUrl)
      .set('Authorization', ctx.userB.bearer)
      .expect(200);
    expect(devicesListB.body).toHaveLength(1);
    expect(devicesListB.body[0].id).not.toBe(userADeviceId);
  });

  it('PATCH /api/v1/notifications/read-all y DELETE /api/v1/notifications de User B dejan intactas todas las filas de User A', async () => {
    // Crear también una notificación propia de User B para validar que solo afecta las suyas
    await request(server())
      .post('/api/v1/auth/password-changed')
      .set('Authorization', ctx.userB.bearer)
      .expect(204);
    await ctx.flushPushDispatch();

    await request(server())
      .get(`${url}/unread-count`)
      .set('Authorization', ctx.userB.bearer)
      .expect(200, { count: 1 });

    // User B marca todas sus notificaciones como leídas
    await request(server())
      .patch(`${url}/read-all`)
      .set('Authorization', ctx.userB.bearer)
      .expect(200, { count: 1 });

    await request(server())
      .get(`${url}/unread-count`)
      .set('Authorization', ctx.userB.bearer)
      .expect(200, { count: 0 });

    // Verificar estado posterior de User A: todas sus filas siguen no leídas (count = 2)
    await request(server())
      .get(`${url}/unread-count`)
      .set('Authorization', ctx.userA.bearer)
      .expect(200, { count: 2 });

    const listAAfterReadAll = await request(server())
      .get(url)
      .set('Authorization', ctx.userA.bearer)
      .expect(200);
    expect(listAAfterReadAll.body.total).toBe(2);
    expect(
      (listAAfterReadAll.body.items as Array<{ isRead: boolean }>).every(
        (item) => item.isRead === false,
      ),
    ).toBe(true);

    // User B elimina todas sus notificaciones
    await request(server())
      .delete(url)
      .set('Authorization', ctx.userB.bearer)
      .expect(200, { count: 1 });

    const listBAfterDelete = await request(server())
      .get(url)
      .set('Authorization', ctx.userB.bearer)
      .expect(200);
    expect(listBAfterDelete.body).toMatchObject({ total: 0, items: [] });

    // Verificar estado posterior de User A: todas sus filas siguen intactas e idénticas
    const listAAfterDelete = await request(server())
      .get(url)
      .set('Authorization', ctx.userA.bearer)
      .expect(200);
    expect(listAAfterDelete.body.total).toBe(2);
    expect(
      (listAAfterDelete.body.items as Array<{ id: string }>).map((n) => n.id),
    ).toEqual(userANotifIds);

    await request(server())
      .get(`${url}/unread-count`)
      .set('Authorization', ctx.userA.bearer)
      .expect(200, { count: 2 });

    for (const id of userANotifIds) {
      const detail = await request(server())
        .get(`${url}/${id}`)
        .set('Authorization', ctx.userA.bearer)
        .expect(200);
      expect(detail.body).toMatchObject({ id, isRead: false, readAt: null });
    }
  });

  it('aisla listados de lectura y despacho push mock entre User A y User B', async () => {
    // User B no ve ninguna notificación de User A
    const listB = await request(server())
      .get(url)
      .set('Authorization', ctx.userB.bearer)
      .expect(200);
    expect(listB.body).toMatchObject({ total: 0, items: [] });

    await request(server())
      .get(`${url}/unread-count`)
      .set('Authorization', ctx.userB.bearer)
      .expect(200, { count: 0 });

    // Todos los push disparados para User A en beforeEach apuntaron únicamente al token de User A
    expect(ctx.pushMock.sent).toHaveLength(2);
    for (const message of ctx.pushMock.sent) {
      expect(message.tokens).toEqual([userAFcmToken]);
      expect(message.tokens).not.toContain(userBFcmToken);
    }
  });
});
