import { jest } from '@jest/globals';
import { BadRequestException, NotFoundException } from '@nestjs/common';
import { MealType, Prisma, type MealLog } from '@prisma/client';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import type { AuthenticatedRequest } from '../../src/auth/jwt-auth.guard';
import { CreateMealDto } from '../../src/meals/dto/create-meal.dto';
import type { MealItemEntity } from '../../src/meals/dto/meal-response.dto';
import { MealsController } from '../../src/meals/meals.controller';
import {
  MealsService,
  type FrozenMealItemSnapshot,
} from '../../src/meals/meals.service';
import { MealQueryDto } from '../../src/meals/dto/meal-query.dto';
import { PrismaService } from '../../src/prisma/prisma.service';
import {
  countInMemory,
  findManyInMemory,
  type InMemoryFindManyArgs,
  type InMemoryWhere,
} from '../support/in-memory-query';

interface StoredMeal extends MealLog {
  items: MealItemEntity[];
}

function createInMemoryMealsPrisma() {
  const meals: StoredMeal[] = [];
  const photos: Array<{ id: string; userId: string }> = [];
  let mealSeq = 1;
  let itemSeq = 1;

  return {
    meals,
    photos,
    photo: {
      findFirst: ({
        where,
      }: {
        where: { id: string; userId: string };
      }): Promise<{ id: string } | null> => {
        const found = photos.find(
          (p) => p.id === where.id && p.userId === where.userId,
        );
        return Promise.resolve(found ? { id: found.id } : null);
      },
    },
    mealLog: {
      create: ({
        data,
      }: {
        data: {
          userId: string;
          eatenAt: Date;
          mealType: MealType;
          notes: string | null;
          photoId: string | null;
          items?: { create: FrozenMealItemSnapshot[] };
        };
      }): Promise<StoredMeal> => {
        const now = new Date('2026-11-11T10:00:00.000Z');
        const mealId = `meal-${mealSeq++}`;
        const createdItems: MealItemEntity[] = (data.items?.create ?? []).map(
          (item) => ({
            id: `item-${itemSeq++}`,
            mealLogId: mealId,
            fdcId: item.fdcId,
            name: item.name,
            servingG: item.servingG,
            kcal: item.kcal,
            proteinG: item.proteinG,
            carbsG: item.carbsG,
            fatG: item.fatG,
            createdAt: now,
            updatedAt: now,
          }),
        );

        const record: StoredMeal = {
          id: mealId,
          userId: data.userId,
          eatenAt: data.eatenAt,
          mealType: data.mealType,
          notes: data.notes,
          photoId: data.photoId,
          createdAt: now,
          updatedAt: now,
          items: createdItems,
        };
        meals.push(record);
        return Promise.resolve(record);
      },

      findMany: (args: InMemoryFindManyArgs): Promise<StoredMeal[]> =>
        Promise.resolve(findManyInMemory(meals, args)),

      count: (args: { where?: InMemoryWhere }): Promise<number> =>
        Promise.resolve(countInMemory(meals, args)),

      findFirst: ({
        where,
      }: {
        where: { id?: string; userId?: string };
      }): Promise<StoredMeal | null> => {
        const found =
          meals.find(
            (m) =>
              (!where.id || m.id === where.id) &&
              (!where.userId || m.userId === where.userId),
          ) ?? null;
        return Promise.resolve(found);
      },

      update: ({
        where,
        data,
      }: {
        where: { id: string };
        data: {
          eatenAt?: Date;
          mealType?: MealType;
          notes?: string | null;
          photoId?: string | null;
          items?: {
            deleteMany: Record<string, never>;
            create: FrozenMealItemSnapshot[];
          };
        };
      }): Promise<StoredMeal> => {
        const record = meals.find((m) => m.id === where.id);
        if (!record) {
          throw new Error('Record not found');
        }
        const now = new Date('2026-11-11T11:00:00.000Z');
        if (data.eatenAt !== undefined) record.eatenAt = data.eatenAt;
        if (data.mealType !== undefined) record.mealType = data.mealType;
        if (data.notes !== undefined) record.notes = data.notes;
        if (data.photoId !== undefined) record.photoId = data.photoId;
        if (data.items !== undefined) {
          record.items = data.items.create.map((item) => ({
            id: `item-${itemSeq++}`,
            mealLogId: record.id,
            fdcId: item.fdcId,
            name: item.name,
            servingG: item.servingG,
            kcal: item.kcal,
            proteinG: item.proteinG,
            carbsG: item.carbsG,
            fatG: item.fatG,
            createdAt: now,
            updatedAt: now,
          }));
        }
        record.updatedAt = now;
        return Promise.resolve(record);
      },

      delete: ({ where }: { where: { id: string } }): Promise<StoredMeal> => {
        const idx = meals.findIndex((m) => m.id === where.id);
        if (idx === -1) {
          throw new Error('Record not found');
        }
        const [removed] = meals.splice(idx, 1);
        return Promise.resolve(removed);
      },
    },
  };
}

describe('MealsModule · Macros, Resumen Diario y Aislamiento (Task W11-04)', () => {
  let service: MealsService;
  let controller: MealsController;
  let store: ReturnType<typeof createInMemoryMealsPrisma>;

  beforeEach(() => {
    store = createInMemoryMealsPrisma();
    service = new MealsService(store as unknown as PrismaService);
    controller = new MealsController(service);
  });

  describe('1. Validación de DTOs y números no negativos', () => {
    it('acepta un arreglo válido de MealItems con porciones y macros no negativos', async () => {
      const dto = plainToInstance(CreateMealDto, {
        eatenAt: '2026-11-04T08:30:00.000Z',
        mealType: MealType.BREAKFAST,
        items: [
          {
            name: 'Avena cocida',
            servingG: 100,
            kcal: 389,
            proteinG: 16.9,
            carbsG: 66.3,
            fatG: 6.9,
          },
        ],
      });

      const errors = await validate(dto);
      expect(errors).toHaveLength(0);
    });

    it('rechaza valores negativos en servingG, kcal, proteinG, carbsG o fatG mediante class-validator', async () => {
      const dto = plainToInstance(CreateMealDto, {
        eatenAt: '2026-11-04T08:30:00.000Z',
        mealType: MealType.BREAKFAST,
        items: [
          {
            name: 'Alimento inválido',
            servingG: -10,
            kcal: -100,
            proteinG: -5,
            carbsG: -20,
            fatG: -2,
          },
        ],
      });

      const errors = await validate(dto);
      expect(errors.length).toBeGreaterThan(0);
      expect(errors[0].property).toBe('items');
      const nestedErrors = errors[0].children?.[0]?.children ?? [];
      const failedProps = nestedErrors.map((e) => e.property);
      expect(failedProps).toEqual(
        expect.arrayContaining([
          'servingG',
          'kcal',
          'proteinG',
          'carbsG',
          'fatG',
        ]),
      );
    });

    it('lanza BadRequestException en el servicio si algún macro o porción es negativo', async () => {
      await expect(
        service.create('user-1', {
          eatenAt: '2026-11-04T08:30:00.000Z',
          mealType: MealType.BREAKFAST,
          items: [
            {
              name: 'Pollo',
              servingG: 150,
              kcal: -50,
              proteinG: 30,
              carbsG: 0,
              fatG: 3,
            },
          ],
        }),
      ).rejects.toThrow(BadRequestException);
    });
  });

  describe('2. Creación anidada, congelamiento de macros y cálculo de totales', () => {
    it('congela los macros al guardar y calcula correctamente los totales sumados de la comida', async () => {
      const mutableInputItem = {
        name: 'Pechuga de pollo',
        fdcId: '171077',
        servingG: 150,
        kcal: 247.5,
        proteinG: 46.5,
        carbsG: 0,
        fatG: 5.4,
      };
      const secondItem = {
        name: 'Arroz blanco cocido',
        servingG: 200,
        kcal: 260,
        proteinG: 5.4,
        carbsG: 56.4,
        fatG: 0.6,
      };

      const created = await service.create('user-1', {
        eatenAt: '2026-11-04T14:00:00.000Z',
        mealType: MealType.LUNCH,
        notes: 'Almuerzo post-entreno',
        items: [mutableInputItem, secondItem],
      });

      // Mutar la fuente original después de guardar no debe alterar lo persistido (Regla M-02)
      mutableInputItem.kcal = 9999;
      mutableInputItem.proteinG = 0;

      expect(created.items).toHaveLength(2);
      expect(created.items[0].kcal).toBe(247.5);
      expect(created.items[0].proteinG).toBe(46.5);
      expect(created.totals).toEqual({
        kcal: 507.5,
        proteinG: 51.9,
        carbsG: 56.4,
        fatG: 6,
      });

      const fetched = await service.findOne('user-1', created.id);
      expect(fetched.items[0].kcal).toBe(247.5);
      expect(fetched.totals.kcal).toBe(507.5);
    });

    it('recalcula los totales al actualizar los alimentos de un MealLog existente', async () => {
      const created = await service.create('user-1', {
        eatenAt: '2026-11-04T20:00:00.000Z',
        mealType: MealType.DINNER,
        items: [
          {
            name: 'Atún en agua',
            servingG: 120,
            kcal: 140,
            proteinG: 30,
            carbsG: 0,
            fatG: 1.2,
          },
        ],
      });

      const updated = await service.update('user-1', created.id, {
        items: [
          {
            name: 'Salmón a la plancha',
            servingG: 180,
            kcal: 360,
            proteinG: 39,
            carbsG: 0,
            fatG: 22,
          },
        ],
      });

      expect(updated.items).toHaveLength(1);
      expect(updated.items[0].name).toBe('Salmón a la plancha');
      expect(updated.totals).toEqual({
        kcal: 360,
        proteinG: 39,
        carbsG: 0,
        fatG: 22,
      });
    });
  });

  describe('3. Resumen diario de nutrición desglosado por tipo de comida', () => {
    it('agrupa y suma macros por BREAKFAST, LUNCH, DINNER y SNACK filtrando por fecha y userId', async () => {
      const reqUser1 = {
        user: { sub: 'user-1', email: 'u1@fittrack.com' },
      } as AuthenticatedRequest;

      await controller.create(reqUser1, {
        eatenAt: '2026-11-04T08:00:00.000Z',
        mealType: MealType.BREAKFAST,
        items: [
          {
            name: 'Huevos revueltos',
            servingG: 120,
            kcal: 180,
            proteinG: 14,
            carbsG: 1.5,
            fatG: 13,
          },
        ],
      });

      await controller.create(reqUser1, {
        eatenAt: '2026-11-04T14:30:00.000Z',
        mealType: MealType.LUNCH,
        items: [
          {
            name: 'Pollo con arroz',
            servingG: 300,
            kcal: 500,
            proteinG: 45,
            carbsG: 55,
            fatG: 8,
          },
        ],
      });

      // Comida de otro día (no debe incluirse en el resumen del 2026-11-04)
      await controller.create(reqUser1, {
        eatenAt: '2026-11-05T09:00:00.000Z',
        mealType: MealType.BREAKFAST,
        items: [
          {
            name: 'Hotcakes',
            servingG: 200,
            kcal: 600,
            proteinG: 12,
            carbsG: 90,
            fatG: 20,
          },
        ],
      });

      // Comida de otro usuario el mismo día (no debe filtrarse en el resumen de user-1)
      await service.create('user-2', {
        eatenAt: '2026-11-04T13:00:00.000Z',
        mealType: MealType.LUNCH,
        items: [
          {
            name: 'Pizza ajena',
            servingG: 400,
            kcal: 1200,
            proteinG: 40,
            carbsG: 140,
            fatG: 50,
          },
        ],
      });

      const summary = await controller.getDailySummary(reqUser1, {
        date: '2026-11-04',
      });

      expect(summary.date).toBe('2026-11-04');
      expect(summary.totals).toEqual({
        kcal: 680,
        proteinG: 59,
        carbsG: 56.5,
        fatG: 21,
      });
      expect(summary.byMealType[MealType.BREAKFAST]).toEqual({
        kcal: 180,
        proteinG: 14,
        carbsG: 1.5,
        fatG: 13,
        mealsCount: 1,
        itemsCount: 1,
      });
      expect(summary.byMealType[MealType.LUNCH]).toEqual({
        kcal: 500,
        proteinG: 45,
        carbsG: 55,
        fatG: 8,
        mealsCount: 1,
        itemsCount: 1,
      });
      expect(summary.byMealType[MealType.DINNER].kcal).toBe(0);
      expect(summary.byMealType[MealType.SNACK].kcal).toBe(0);
    });

    it('lanza BadRequestException cuando el rango de fechas es inválido (from > to)', async () => {
      await expect(
        service.getDailySummary('user-1', {
          from: '2026-11-10T00:00:00.000Z',
          to: '2026-11-04T00:00:00.000Z',
        }),
      ).rejects.toThrow(BadRequestException);
    });
  });

  describe('4. Aislamiento estricto entre usuarios (Regla S4 · 404 Not Found)', () => {
    it('retorna 404 NotFoundException al consultar, actualizar o borrar una comida de otro usuario', async () => {
      const ownerMeal = await service.create('user-owner', {
        eatenAt: '2026-11-04T08:30:00.000Z',
        mealType: MealType.SNACK,
        items: [
          {
            name: 'Yogurt griego',
            servingG: 150,
            kcal: 130,
            proteinG: 15,
            carbsG: 6,
            fatG: 4,
          },
        ],
      });

      await expect(
        service.findOne('user-intruder', ownerMeal.id),
      ).rejects.toThrow(NotFoundException);

      await expect(
        service.update('user-intruder', ownerMeal.id, {
          notes: 'Intento de modificación ajena',
        }),
      ).rejects.toThrow(NotFoundException);

      await expect(
        service.remove('user-intruder', ownerMeal.id),
      ).rejects.toThrow(NotFoundException);

      const intruderMeals = await service.findAll('user-intruder');
      expect(intruderMeals.items).toHaveLength(0);
      expect(intruderMeals.total).toBe(0);
    });
  });

  describe('4. AUD-06 · photoId solo acepta fotos del propio usuario', () => {
    const baseMeal = {
      eatenAt: '2026-11-30T13:00:00.000Z',
      mealType: MealType.LUNCH,
    };

    beforeEach(() => {
      store.photos.push(
        { id: 'photo-user-1', userId: 'user-1' },
        { id: 'photo-user-2', userId: 'user-2' },
      );
    });

    it('crear con la foto de otro usuario responde 404 y no guarda nada', async () => {
      const createSpy = jest.spyOn(store.mealLog, 'create');

      await expect(
        service.create('user-1', { ...baseMeal, photoId: 'photo-user-2' }),
      ).rejects.toThrow(new NotFoundException('Foto no encontrada'));

      expect(createSpy).not.toHaveBeenCalled();
      expect(store.meals).toHaveLength(0);
    });

    it('crear con un photoId inexistente responde 404 y no guarda nada', async () => {
      const createSpy = jest.spyOn(store.mealLog, 'create');

      await expect(
        service.create('user-1', { ...baseMeal, photoId: 'no-existe' }),
      ).rejects.toBeInstanceOf(NotFoundException);

      expect(createSpy).not.toHaveBeenCalled();
      expect(store.meals).toHaveLength(0);
    });

    it('crear con una foto propia guarda la comida con su photoId', async () => {
      const meal = await service.create('user-1', {
        ...baseMeal,
        photoId: 'photo-user-1',
      });

      expect(meal.photoId).toBe('photo-user-1');
      expect(store.meals[0].photoId).toBe('photo-user-1');
    });

    it('crear sin photoId no consulta fotos y guarda null', async () => {
      const findPhotoSpy = jest.spyOn(store.photo, 'findFirst');

      const meal = await service.create('user-1', baseMeal);

      expect(meal.photoId).toBeNull();
      expect(findPhotoSpy).not.toHaveBeenCalled();
    });

    it('editar con la foto de otro usuario responde 404 y no modifica la comida', async () => {
      const meal = await service.create('user-1', {
        ...baseMeal,
        notes: 'Original',
        photoId: 'photo-user-1',
      });
      const updateSpy = jest.spyOn(store.mealLog, 'update');

      await expect(
        service.update('user-1', meal.id, {
          notes: 'Cambiada',
          photoId: 'photo-user-2',
        }),
      ).rejects.toThrow(new NotFoundException('Foto no encontrada'));

      expect(updateSpy).not.toHaveBeenCalled();
      expect(store.meals[0].photoId).toBe('photo-user-1');
      expect(store.meals[0].notes).toBe('Original');
    });

    it('editar con un photoId inexistente responde 404 y no modifica la comida', async () => {
      const meal = await service.create('user-1', baseMeal);
      const updateSpy = jest.spyOn(store.mealLog, 'update');

      await expect(
        service.update('user-1', meal.id, { photoId: 'no-existe' }),
      ).rejects.toBeInstanceOf(NotFoundException);

      expect(updateSpy).not.toHaveBeenCalled();
      expect(store.meals[0].photoId).toBeNull();
    });

    it('editar con una foto propia la guarda y con cadena vacía la quita sin consultar fotos', async () => {
      const meal = await service.create('user-1', baseMeal);

      const withPhoto = await service.update('user-1', meal.id, {
        photoId: 'photo-user-1',
      });
      expect(withPhoto.photoId).toBe('photo-user-1');

      const findPhotoSpy = jest.spyOn(store.photo, 'findFirst');
      const withoutPhoto = await service.update('user-1', meal.id, {
        photoId: '',
      });
      expect(withoutPhoto.photoId).toBeNull();
      expect(findPhotoSpy).not.toHaveBeenCalled();
    });

    it('si la foto se borra entre la comprobación y el guardado, la FK se traduce a 404', async () => {
      const fkError = new Prisma.PrismaClientKnownRequestError(
        'Foreign key constraint violated: `MealLog_photoId_fkey`',
        {
          code: 'P2003',
          clientVersion: Prisma.prismaVersion.client,
          meta: { modelName: 'MealLog', constraint: 'MealLog_photoId_fkey' },
        },
      );
      jest.spyOn(store.mealLog, 'create').mockRejectedValueOnce(fkError);

      await expect(
        service.create('user-1', { ...baseMeal, photoId: 'photo-user-1' }),
      ).rejects.toThrow(new NotFoundException('Foto no encontrada'));
    });
  });
});

describe('MealsService · listado paginado y resumen acotado (AUD-07)', () => {
  let service: MealsService;
  let store: ReturnType<typeof createInMemoryMealsPrisma>;

  const item = {
    name: 'Avena',
    servingG: 40,
    kcal: 150,
    proteinG: 5,
    carbsG: 27,
    fatG: 3,
  };

  async function seed(count: number) {
    for (let index = 0; index < count; index++) {
      await service.create('user-1', {
        eatenAt: new Date(
          Date.UTC(2026, 10, 1, 8) + index * 60 * 60 * 1000,
        ).toISOString(),
        mealType: MealType.SNACK,
        items: [item],
      });
    }
  }

  beforeEach(() => {
    store = createInMemoryMealsPrisma();
    service = new MealsService(store as unknown as PrismaService);
  });

  it('usa página 1 y 20 por defecto, con total y orden eatenAt desc, id desc', async () => {
    await seed(22);
    const findMany = jest.spyOn(store.mealLog, 'findMany');
    const count = jest.spyOn(store.mealLog, 'count');

    const page = await service.findAll('user-1');

    expect(page).toMatchObject({ total: 22, page: 1, pageSize: 20 });
    expect(page.items).toHaveLength(20);
    expect(page.items[0]?.eatenAt.toISOString()).toBe(
      '2026-11-02T05:00:00.000Z',
    );
    expect(findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { userId: 'user-1' },
        orderBy: [{ eatenAt: 'desc' }, { id: 'desc' }],
        skip: 0,
        take: 20,
      }),
    );
    expect(count).toHaveBeenCalledWith({ where: { userId: 'user-1' } });
  });

  it('la página 2 trae el resto sin repetir', async () => {
    await seed(5);
    const first = await service.findAll('user-1', { page: 1, pageSize: 3 });
    const second = await service.findAll('user-1', { page: 2, pageSize: 3 });
    const ids = [...first.items, ...second.items].map((meal) => meal.id);
    expect(second.items).toHaveLength(2);
    expect(new Set(ids).size).toBe(5);
  });

  it('filtra por from/to sobre eatenAt y rechaza from > to', async () => {
    await seed(4);
    const page = await service.findAll('user-1', {
      from: '2026-11-01T09:00:00.000Z',
      to: '2026-11-01T10:00:00.000Z',
    });
    expect(page.total).toBe(2);
    await expect(
      service.findAll('user-1', {
        from: '2026-11-02T00:00:00.000Z',
        to: '2026-11-01T00:00:00.000Z',
      }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('el resumen rechaza un rango mayor a 366 días', async () => {
    await expect(
      service.getDailySummary('user-1', {
        from: '0001-01-01',
        to: '9999-12-31',
      }),
    ).rejects.toThrow('El rango del resumen no puede superar 366 días');
    await expect(
      service.getDailySummary('user-1', {
        from: '2025-01-01T00:00:00.000Z',
        to: '2026-01-02T00:00:00.001Z',
      }),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('el resumen acepta exactamente 366 días', async () => {
    const summary = await service.getDailySummary('user-1', {
      from: '2024-01-01',
      to: '2024-12-31',
    });
    expect(summary.from).toBe('2024-01-01T00:00:00.000Z');
    expect(summary.to).toBe('2024-12-31T23:59:59.999Z');
  });

  it('MealQueryDto rechaza pageSize > 100 igual que exercises', async () => {
    const errors = await validate(
      plainToInstance(MealQueryDto, { pageSize: '101', page: '1' }),
    );
    expect(errors.flatMap((e) => Object.values(e.constraints ?? {}))).toEqual([
      'pageSize no puede exceder 100',
    ]);
  });
});
