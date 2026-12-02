import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { MealType, Prisma, type MealLog } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateMealItemDto } from './dto/create-meal-item.dto';
import { CreateMealDto } from './dto/create-meal.dto';
import {
  DailyNutritionSummaryDto,
  DailySummaryQueryDto,
  MealTypeMacroBreakdownDto,
} from './dto/daily-nutrition-summary.dto';
import {
  resolveListRange,
  resolvePage,
} from '../common/pagination/page-query.dto';
import { MealPageResponseDto } from './dto/meal-page-response.dto';
import { MealQueryDto } from './dto/meal-query.dto';
import { UpdateMealDto } from './dto/update-meal.dto';
import { MealResponseDto, type MealItemEntity } from './dto/meal-response.dto';

export interface FrozenMealItemSnapshot {
  name: string;
  fdcId: string | null;
  servingG: number;
  kcal: number;
  proteinG: number;
  carbsG: number;
  fatG: number;
}

/** Rango máximo del resumen nutricional (AUD-07): un año bisiesto. */
export const MAX_SUMMARY_RANGE_DAYS = 366;
const DAY_MS = 24 * 60 * 60 * 1000;

const PAGE_ORDER: Array<{ eatenAt: 'desc' } | { id: 'desc' }> = [
  { eatenAt: 'desc' },
  { id: 'desc' },
];

export type MealLogWithItems = MealLog & { items?: MealItemEntity[] };

interface MealLogDelegate {
  create(args: {
    data: {
      userId: string;
      eatenAt: Date;
      mealType: MealType;
      notes: string | null;
      photoId: string | null;
      items?: { create: FrozenMealItemSnapshot[] };
    };
    include?: { items: boolean };
  }): Promise<MealLogWithItems>;
  findMany(args: {
    where: {
      userId: string;
      eatenAt?: { gte?: Date; lte?: Date };
    };
    include?: { items: boolean };
    orderBy?:
      { eatenAt: 'asc' | 'desc' } | Array<{ eatenAt: 'desc' } | { id: 'desc' }>;
    skip?: number;
    take?: number;
  }): Promise<MealLogWithItems[]>;
  count(args: {
    where: { userId: string; eatenAt?: { gte?: Date; lte?: Date } };
  }): Promise<number>;
  findFirst(args: {
    where: { id: string; userId: string };
    include?: { items: boolean };
  }): Promise<MealLogWithItems | null>;
  update(args: {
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
    include?: { items: boolean };
  }): Promise<MealLogWithItems>;
  delete(args: { where: { id: string } }): Promise<MealLog>;
}

@Injectable()
export class MealsService {
  constructor(private readonly prisma: PrismaService) {}

  private get mealLog(): MealLogDelegate {
    return this.prisma.mealLog as unknown as MealLogDelegate;
  }

  async create(userId: string, dto: CreateMealDto): Promise<MealResponseDto> {
    if (!dto.mealType || !Object.values(MealType).includes(dto.mealType)) {
      throw new BadRequestException(
        `mealType inválido. Debe ser uno de: ${Object.values(MealType).join(', ')}`,
      );
    }

    const frozenItems = this.freezeMealItems(dto.items ?? []);
    const photoId = dto.photoId || null;
    if (photoId) await this.assertOwnPhoto(userId, photoId);

    const meal = await this.withPhotoFkAs404(() =>
      this.mealLog.create({
        data: {
          userId,
          eatenAt: new Date(dto.eatenAt),
          mealType: dto.mealType,
          notes: dto.notes ?? null,
          photoId,
          items:
            frozenItems.length > 0
              ? {
                  create: frozenItems,
                }
              : undefined,
        },
        include: { items: true },
      }),
    );

    return MealResponseDto.fromEntity(meal);
  }

  /**
   * Comidas paginadas (AUD-07): `page`/`pageSize` como `GET /exercises`,
   * orden `eatenAt desc, id desc` y rango opcional sobre `eatenAt`.
   */
  async findAll(
    userId: string,
    query: MealQueryDto = {},
  ): Promise<MealPageResponseDto> {
    const { page, pageSize, skip } = resolvePage(query);
    const eatenAt = resolveListRange(query.from, query.to);
    const where = eatenAt ? { userId, eatenAt } : { userId };
    const [meals, total] = await Promise.all([
      this.mealLog.findMany({
        where,
        include: { items: true },
        orderBy: PAGE_ORDER,
        skip,
        take: pageSize,
      }),
      this.mealLog.count({ where }),
    ]);

    return {
      items: meals.map((m) => MealResponseDto.fromEntity(m)),
      total,
      page,
      pageSize,
    };
  }

  async findOne(userId: string, id: string): Promise<MealResponseDto> {
    const meal = await this.mealLog.findFirst({
      where: { id, userId },
      include: { items: true },
    });

    if (!meal) {
      throw new NotFoundException('Comida no encontrada');
    }

    return MealResponseDto.fromEntity(meal);
  }

  async update(
    userId: string,
    id: string,
    dto: UpdateMealDto,
  ): Promise<MealResponseDto> {
    if (
      dto.mealType !== undefined &&
      !Object.values(MealType).includes(dto.mealType)
    ) {
      throw new BadRequestException(
        `mealType inválido. Debe ser uno de: ${Object.values(MealType).join(', ')}`,
      );
    }

    const existing = await this.mealLog.findFirst({
      where: { id, userId },
    });

    if (!existing) {
      throw new NotFoundException('Comida no encontrada');
    }

    const frozenItems =
      dto.items !== undefined ? this.freezeMealItems(dto.items) : undefined;
    const photoId = dto.photoId !== undefined ? dto.photoId || null : undefined;
    if (photoId) await this.assertOwnPhoto(userId, photoId);

    const updated = await this.withPhotoFkAs404(() =>
      this.mealLog.update({
        where: { id },
        data: {
          eatenAt: dto.eatenAt ? new Date(dto.eatenAt) : undefined,
          mealType: dto.mealType !== undefined ? dto.mealType : undefined,
          notes:
            dto.notes !== undefined
              ? dto.notes
                ? dto.notes
                : null
              : undefined,
          photoId,
          items:
            frozenItems !== undefined
              ? {
                  deleteMany: {},
                  create: frozenItems,
                }
              : undefined,
        },
        include: { items: true },
      }),
    );

    return MealResponseDto.fromEntity(updated);
  }

  async remove(userId: string, id: string): Promise<void> {
    const existing = await this.mealLog.findFirst({
      where: { id, userId },
    });

    if (!existing) {
      throw new NotFoundException('Comida no encontrada');
    }

    await this.mealLog.delete({
      where: { id },
    });
  }

  /**
   * AUD-06: `photoId` solo puede apuntar a una foto del mismo usuario. Una foto
   * ajena o inexistente responde 404 (regla S4, nunca 403) antes de guardar.
   */
  private async assertOwnPhoto(userId: string, photoId: string): Promise<void> {
    const photo = await this.prisma.photo.findFirst({
      where: { id: photoId, userId },
      select: { id: true },
    });
    if (!photo) throw new NotFoundException('Foto no encontrada');
  }

  /**
   * Si la foto se borra entre la comprobación y el guardado, la FK
   * `MealLog_photoId_fkey` rechaza la escritura (P2003): se responde el mismo
   * 404 en lugar de un 500.
   */
  private async withPhotoFkAs404<T>(write: () => Promise<T>): Promise<T> {
    try {
      return await write();
    } catch (error) {
      if (
        error instanceof Prisma.PrismaClientKnownRequestError &&
        error.code === 'P2003' &&
        // Prisma 6 informa `constraint`; versiones previas, `field_name`.
        String(error.meta?.constraint ?? error.meta?.field_name ?? '').includes(
          'photoId',
        )
      ) {
        throw new NotFoundException('Foto no encontrada');
      }
      throw error;
    }
  }

  async getDailySummary(
    userId: string,
    query: DailySummaryQueryDto = {},
  ): Promise<DailyNutritionSummaryDto> {
    const { startDate, endDate, dateLabel } = this.resolveDateWindow(query);

    const meals = await this.mealLog.findMany({
      where: {
        userId,
        eatenAt: {
          gte: startDate,
          lte: endDate,
        },
      },
      include: { items: true },
      orderBy: { eatenAt: 'asc' },
    });

    const round2 = (value: number): number => Math.round(value * 100) / 100;
    const emptyBreakdown = (): MealTypeMacroBreakdownDto => ({
      kcal: 0,
      proteinG: 0,
      carbsG: 0,
      fatG: 0,
      mealsCount: 0,
      itemsCount: 0,
    });

    const byMealType: Record<MealType, MealTypeMacroBreakdownDto> = {
      [MealType.BREAKFAST]: emptyBreakdown(),
      [MealType.LUNCH]: emptyBreakdown(),
      [MealType.DINNER]: emptyBreakdown(),
      [MealType.SNACK]: emptyBreakdown(),
    };

    const userMeals = meals.filter(
      (meal) =>
        meal.userId === userId &&
        meal.eatenAt >= startDate &&
        meal.eatenAt <= endDate,
    );

    for (const meal of userMeals) {
      const bucket = byMealType[meal.mealType];
      if (!bucket) continue;

      const items = meal.items ?? [];
      const mealTotals = MealResponseDto.calculateTotals(items);

      bucket.mealsCount += 1;
      bucket.itemsCount += items.length;
      bucket.kcal = round2(bucket.kcal + mealTotals.kcal);
      bucket.proteinG = round2(bucket.proteinG + mealTotals.proteinG);
      bucket.carbsG = round2(bucket.carbsG + mealTotals.carbsG);
      bucket.fatG = round2(bucket.fatG + mealTotals.fatG);
    }

    const totals = MealResponseDto.calculateTotals(Object.values(byMealType));

    return {
      date: dateLabel,
      from: startDate.toISOString(),
      to: endDate.toISOString(),
      totals,
      byMealType,
    };
  }

  private resolveDateWindow(query: DailySummaryQueryDto): {
    startDate: Date;
    endDate: Date;
    dateLabel: string;
  } {
    if (query.from || query.to) {
      const baseFrom = query.from ?? query.to!;
      const baseTo = query.to ?? query.from!;
      const startDate = new Date(baseFrom);
      const endDate = new Date(baseTo);

      if (
        Number.isNaN(startDate.getTime()) ||
        Number.isNaN(endDate.getTime())
      ) {
        throw new BadRequestException('Rango de fechas inválido');
      }

      if (!baseFrom.includes('T')) {
        startDate.setUTCHours(0, 0, 0, 0);
      }
      if (!baseTo.includes('T')) {
        endDate.setUTCHours(23, 59, 59, 999);
      }

      if (startDate > endDate) {
        throw new BadRequestException(
          'La fecha inicial (from) no puede ser posterior a la fecha final (to)',
        );
      }

      // 366 días completos: de 00:00:00.000 del primero a 23:59:59.999 del último.
      if (
        endDate.getTime() - startDate.getTime() >=
        MAX_SUMMARY_RANGE_DAYS * DAY_MS
      ) {
        throw new BadRequestException(
          `El rango del resumen no puede superar ${MAX_SUMMARY_RANGE_DAYS} días`,
        );
      }

      return {
        startDate,
        endDate,
        dateLabel: startDate.toISOString().slice(0, 10),
      };
    }

    const target = query.date ? new Date(query.date) : new Date();
    if (Number.isNaN(target.getTime())) {
      throw new BadRequestException('Fecha inválida para el resumen diario');
    }

    const dateLabel = target.toISOString().slice(0, 10);
    const startDate = new Date(`${dateLabel}T00:00:00.000Z`);
    const endDate = new Date(`${dateLabel}T23:59:59.999Z`);

    return { startDate, endDate, dateLabel };
  }

  /**
   * Copia y congela explícitamente los valores nutricionales de cada alimento (Regla M-02),
   * validando que porciones y macronutrientes sean números no negativos.
   */
  private freezeMealItems(
    items: CreateMealItemDto[],
  ): FrozenMealItemSnapshot[] {
    return items.map((item, index) => {
      const numericFields: Array<
        keyof Pick<
          CreateMealItemDto,
          'servingG' | 'kcal' | 'proteinG' | 'carbsG' | 'fatG'
        >
      > = ['servingG', 'kcal', 'proteinG', 'carbsG', 'fatG'];

      for (const field of numericFields) {
        const value = item[field];
        if (typeof value !== 'number' || Number.isNaN(value) || value < 0) {
          throw new BadRequestException(
            `items[${index}].${field} debe ser un número no negativo`,
          );
        }
      }

      if (!item.name || typeof item.name !== 'string' || !item.name.trim()) {
        throw new BadRequestException(`items[${index}].name es obligatorio`);
      }

      return Object.freeze({
        name: String(item.name).trim(),
        fdcId: item.fdcId ? String(item.fdcId) : null,
        servingG: Number(item.servingG),
        kcal: Number(item.kcal),
        proteinG: Number(item.proteinG),
        carbsG: Number(item.carbsG),
        fatG: Number(item.fatG),
      });
    });
  }
}
