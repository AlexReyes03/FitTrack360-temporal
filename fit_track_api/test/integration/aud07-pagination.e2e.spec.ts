import { MealType } from '@prisma/client';
import request from 'supertest';
import {
  createW11TestingContext,
  type StoredMealRecord,
  type StoredWorkoutSessionRecord,
  type W11IntegrationContext,
} from './w11-test-setup';

/**
 * AUD-07 (#267): historiales paginados como `GET /exercises` (page/pageSize,
 * máximo 100 → 400) y resumen nutricional con rango máximo de 366 días.
 */
const BASE = new Date('2026-11-30T12:00:00.000Z').getTime();
const HOUR = 60 * 60 * 1000;

function session(
  userId: string,
  index: number,
  startedAt = new Date(BASE - index * HOUR),
): StoredWorkoutSessionRecord {
  const id = `w-${String(index).padStart(3, '0')}`;
  return {
    id,
    userId,
    routineId: null,
    startedAt,
    endedAt: new Date(startedAt.getTime() + 30 * 60 * 1000),
    location: null,
    notes: `Sesión ${index}`,
    createdAt: startedAt,
    updatedAt: startedAt,
    sets: [
      {
        id: `${id}-s1`,
        sessionId: id,
        exerciseId: '0025',
        exercise: { id: '0025', name: 'Press de banca' },
        order: 1,
        weight: 40 + index,
        reps: 10,
        rpe: null,
        rir: null,
        createdAt: startedAt,
        updatedAt: startedAt,
      },
    ],
  };
}

function meal(userId: string, index: number, eatenAt: Date): StoredMealRecord {
  return {
    id: `m-${String(index).padStart(3, '0')}`,
    userId,
    eatenAt,
    mealType: MealType.LUNCH,
    notes: null,
    photoId: null,
    createdAt: eatenAt,
    updatedAt: eatenAt,
    items: [
      {
        id: `m-${index}-i1`,
        mealLogId: `m-${String(index).padStart(3, '0')}`,
        name: 'Arroz',
        fdcId: null,
        servingG: 100,
        kcal: 100,
        proteinG: 2,
        carbsG: 22,
        fatG: 0.5,
        createdAt: eatenAt,
        updatedAt: eatenAt,
      },
    ],
  } as unknown as StoredMealRecord;
}

describe('AUD-07 · historiales paginados y resumen acotado', () => {
  let ctx: W11IntegrationContext;
  const server = () => ctx.app.getHttpServer();
  const asA = (path: string) =>
    request(server())
      .get(path)
      .set('Authorization', `Bearer ${ctx.userA.accessToken}`);

  beforeEach(async () => {
    ctx = await createW11TestingContext();
  });

  afterEach(async () => {
    await ctx.app.close();
  });

  it('Swagger documenta page/pageSize/from/to y el sobre paginado', async () => {
    const res = await request(server()).get('/api/docs-json').expect(200);
    const doc = res.body as {
      paths: Record<
        string,
        Record<string, { parameters?: { name: string }[] }>
      >;
      components: { schemas: Record<string, { properties?: object }> };
    };
    for (const path of ['/api/v1/workouts', '/api/v1/meals']) {
      const names = (doc.paths[path]?.get?.parameters ?? []).map((p) => p.name);
      expect(names).toEqual(
        expect.arrayContaining(['page', 'pageSize', 'from', 'to']),
      );
    }
    for (const schema of ['WorkoutPageResponseDto', 'MealPageResponseDto']) {
      expect(
        Object.keys(doc.components.schemas[schema]?.properties ?? {}),
      ).toEqual(expect.arrayContaining(['items', 'total', 'page', 'pageSize']));
    }
  });

  describe('GET /api/v1/workouts', () => {
    beforeEach(() => {
      for (let i = 0; i < 25; i++) {
        ctx.store.workoutSessions.push(session(ctx.userA.id, i));
      }
      ctx.store.workoutSessions.push(session(ctx.userB.id, 900));
    });

    it('sin parámetros devuelve la página 1 de 20 con el total del usuario', async () => {
      const res = await asA('/api/v1/workouts').expect(200);
      expect(res.body).toMatchObject({ total: 25, page: 1, pageSize: 20 });
      expect(res.body.items).toHaveLength(20);
      expect(res.body.items[0].id).toBe('w-000');
      expect(res.body.items[19].id).toBe('w-019');
    });

    it('la página 2 trae el resto sin repetir ni saltar sesiones', async () => {
      const first = await asA('/api/v1/workouts?page=1&pageSize=10');
      const second = await asA('/api/v1/workouts?page=2&pageSize=10');
      const third = await asA('/api/v1/workouts?page=3&pageSize=10');
      const ids = [
        ...first.body.items,
        ...second.body.items,
        ...third.body.items,
      ].map((item: { id: string }) => item.id);
      expect(third.body.items).toHaveLength(5);
      expect(new Set(ids).size).toBe(25);
      expect(ids).toEqual(
        Array.from({ length: 25 }, (_, i) => `w-${String(i).padStart(3, '0')}`),
      );
    });

    it('una página fuera de rango responde 200 con items vacíos', async () => {
      const res = await asA('/api/v1/workouts?page=9&pageSize=10').expect(200);
      expect(res.body).toMatchObject({ items: [], total: 25, page: 9 });
    });

    it('rechaza pageSize mayor a 100 o página inválida con 400 estándar ({ code, message, requestId })', async () => {
      const big = await asA('/api/v1/workouts?pageSize=101').expect(400);
      expect(big.body).toMatchObject({ code: 'VALIDATION_ERROR' });
      expect(big.body.message).toContain('pageSize no puede exceder 100');
      expect(big.body.requestId).toEqual(expect.any(String));
      await asA('/api/v1/workouts?page=0').expect(400);
      await asA('/api/v1/workouts?pageSize=abc').expect(400);
      await asA('/api/v1/workouts?pageSize=100').expect(200);
    });

    it('ordena de forma estable por startedAt desc y luego id desc', async () => {
      const tie = new Date('2027-01-01T08:00:00.000Z');
      ctx.store.workoutSessions.push(
        session(ctx.userA.id, 101, tie),
        session(ctx.userA.id, 103, tie),
        session(ctx.userA.id, 102, tie),
      );
      const res = await asA('/api/v1/workouts?pageSize=4').expect(200);
      expect(res.body.items.map((item: { id: string }) => item.id)).toEqual([
        'w-103',
        'w-102',
        'w-101',
        'w-000',
      ]);
    });

    it('la comparación cruza el borde de la página', async () => {
      const first = await asA('/api/v1/workouts?pageSize=10').expect(200);
      const last = first.body.items[9];
      expect(last.id).toBe('w-009');
      expect(last.comparison.previousSessionId).toBe('w-010');
      expect(last.lastMarks[0]).toMatchObject({
        sessionId: 'w-010',
        weight: 50,
      });
    });

    it('filtra por rango de startedAt y valida que from no supere to', async () => {
      const from = new Date(BASE - 4 * HOUR).toISOString();
      const to = new Date(BASE - 2 * HOUR).toISOString();
      const res = await asA(
        `/api/v1/workouts?from=${from}&to=${to}&pageSize=100`,
      ).expect(200);
      expect(res.body.total).toBe(3);
      expect(res.body.items.map((item: { id: string }) => item.id)).toEqual([
        'w-002',
        'w-003',
        'w-004',
      ]);
      const bad = await asA(`/api/v1/workouts?from=${to}&to=${from}`).expect(
        400,
      );
      expect(bad.body.code).toBe('VALIDATION_ERROR');
      await asA('/api/v1/workouts?to=ayer').expect(400);
    });

    it('rechaza toId sin to con el código de validación', async () => {
      const res = await asA('/api/v1/workouts?toId=w-001').expect(400);
      expect(res.body.code).toBe('VALIDATION_ERROR');
      expect(res.body.message).toContain('to');
    });
  });

  describe('GET /api/v1/meals', () => {
    beforeEach(() => {
      for (let i = 0; i < 23; i++) {
        ctx.store.meals.push(meal(ctx.userA.id, i, new Date(BASE - i * HOUR)));
      }
      ctx.store.meals.push(meal(ctx.userB.id, 900, new Date(BASE)));
    });

    it('pagina con el mismo sobre que exercises', async () => {
      const first = await asA('/api/v1/meals').expect(200);
      expect(first.body).toMatchObject({ total: 23, page: 1, pageSize: 20 });
      expect(first.body.items).toHaveLength(20);
      expect(first.body.items[0].id).toBe('m-000');
      expect(first.body.items[0].totals.kcal).toBe(100);
      const second = await asA('/api/v1/meals?page=2').expect(200);
      expect(second.body.items.map((item: { id: string }) => item.id)).toEqual([
        'm-020',
        'm-021',
        'm-022',
      ]);
    });

    it('rechaza pageSize mayor a 100 con 400', async () => {
      const res = await asA('/api/v1/meals?pageSize=500').expect(400);
      expect(res.body.code).toBe('VALIDATION_ERROR');
      expect(res.body.message).toContain('pageSize no puede exceder 100');
    });

    it('acota por eatenAt para pedir solo un día', async () => {
      const from = new Date(BASE - 1 * HOUR).toISOString();
      const to = new Date(BASE).toISOString();
      const res = await asA(`/api/v1/meals?from=${from}&to=${to}`).expect(200);
      expect(res.body.total).toBe(2);
      expect(res.body.items.map((item: { id: string }) => item.id)).toEqual([
        'm-000',
        'm-001',
      ]);
    });
  });

  describe('GET /api/v1/meals/summary', () => {
    it('rechaza un rango mayor a 366 días con 400 y mensaje en español', async () => {
      const res = await asA(
        '/api/v1/meals/summary?from=0001-01-01&to=9999-12-31',
      ).expect(400);
      expect(res.body).toMatchObject({
        code: 'VALIDATION_ERROR',
        message: 'El rango del resumen no puede superar 366 días',
      });
      await asA('/api/v1/meals/summary?from=2024-01-01&to=2025-01-01').expect(
        400,
      );
    });

    it('acepta un año bisiesto completo (366 días)', async () => {
      const res = await asA(
        '/api/v1/meals/summary?from=2024-01-01&to=2024-12-31',
      ).expect(200);
      expect(res.body.from).toBe('2024-01-01T00:00:00.000Z');
      expect(res.body.to).toBe('2024-12-31T23:59:59.999Z');
    });
  });
});
