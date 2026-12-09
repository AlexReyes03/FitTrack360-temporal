import { Injectable, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { FoodItemDto } from './dto/food-item.dto';
import {
  USDA_HTTP_TIMEOUT_MS,
  USDA_SEARCH_ENDPOINT,
  USDA_SEARCH_PAGE_SIZE,
  UsdaHttpClient,
} from './usda-http.client';
import { toUsdaQuery } from './spanish-food-terms';

export const USDA_UNAVAILABLE_CODE = 'USDA_UNAVAILABLE';
export const USDA_UNAVAILABLE_MESSAGE =
  'Servicio nutricional no disponible temporalmente';

interface UsdaNutrientRaw {
  nutrientId?: number;
  nutrientNumber?: string;
  value?: number;
  amount?: number;
}

interface UsdaFoodRaw {
  fdcId?: unknown;
  description?: unknown;
  dataType?: unknown;
  brandOwner?: unknown;
  foodNutrients?: UsdaNutrientRaw[];
}

interface UsdaSearchRaw {
  foods?: unknown;
}

interface NutrientKey {
  id: number;
  number: string;
  /** Factor para llevar el valor a la unidad del DTO (kJ → kcal). */
  factor?: number;
}

/**
 * Candidatos por macro, en orden de preferencia. Los alimentos Foundation
 * (p. ej. «Chicken, breast, boneless, skinless, raw») no traen el 1008: su
 * energía viene como Atwater específico (2048) o general (2047). Sin estos
 * respaldos la app registraba 0 kcal.
 */
const NUTRIENT: Record<
  'kcal' | 'proteinG' | 'carbsG' | 'fatG',
  readonly NutrientKey[]
> = {
  kcal: [
    { id: 1008, number: '208' },
    { id: 2048, number: '958' },
    { id: 2047, number: '957' },
    { id: 1062, number: '268', factor: 1 / 4.184 },
  ],
  proteinG: [{ id: 1003, number: '203' }],
  fatG: [
    { id: 1004, number: '204' },
    { id: 1085, number: '298' },
  ],
  carbsG: [
    { id: 1005, number: '205' },
    { id: 1050, number: '205.2' },
  ],
};

/**
 * Los genéricos (Foundation, SR Legacy, FNDDS) van antes que los de marca:
 * para «chicken breast» USDA pone primero diez «CHICKEN BREAST» de marca
 * indistinguibles entre sí.
 */
const BRANDED_DATA_TYPE = 'Branded';

@Injectable()
export class UsdaFoodService {
  constructor(
    private readonly config: ConfigService,
    private readonly http: UsdaHttpClient,
  ) {}

  async search(query: string): Promise<FoodItemDto[]> {
    const trimmed = query.trim();
    if (!trimmed) {
      return [];
    }

    const apiKey = this.config.get<string>('USDA_FDC_API_KEY')?.trim();
    if (!apiKey) {
      throw unavailable();
    }

    const url = new URL(USDA_SEARCH_ENDPOINT);
    url.searchParams.set('query', toUsdaQuery(trimmed));
    url.searchParams.set('pageSize', String(USDA_SEARCH_PAGE_SIZE));
    url.searchParams.set('api_key', apiKey);

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), USDA_HTTP_TIMEOUT_MS);

    try {
      const response = await this.http.get(url, { signal: controller.signal });
      if (!response.ok) {
        throw unavailable();
      }
      const payload = (await response.json()) as UsdaSearchRaw;
      return normalizeFoods(payload).slice(0, USDA_SEARCH_PAGE_SIZE);
    } catch (error) {
      if (error instanceof ServiceUnavailableException) {
        throw error;
      }
      throw unavailable();
    } finally {
      clearTimeout(timer);
    }
  }
}

function unavailable(): ServiceUnavailableException {
  return new ServiceUnavailableException({
    code: USDA_UNAVAILABLE_CODE,
    message: USDA_UNAVAILABLE_MESSAGE,
  });
}

function normalizeFoods(payload: UsdaSearchRaw): FoodItemDto[] {
  if (!Array.isArray(payload.foods)) {
    return [];
  }
  const generic: FoodItemDto[] = [];
  const branded: FoodItemDto[] = [];
  for (const food of payload.foods) {
    const item = normalizeFood(food);
    if (!item) continue;
    const dataType = (food as UsdaFoodRaw).dataType;
    (dataType === BRANDED_DATA_TYPE ? branded : generic).push(item);
  }
  return [...generic, ...branded];
}

function normalizeFood(food: unknown): FoodItemDto | null {
  if (!food || typeof food !== 'object') {
    return null;
  }
  const raw = food as UsdaFoodRaw;
  const fdcId = readFdcId(raw.fdcId);
  if (fdcId === null) {
    return null;
  }

  const nutrients = Array.isArray(raw.foodNutrients) ? raw.foodNutrients : [];
  const label = readLabel(raw.description);
  const brandOwner = readBrand(raw.brandOwner);

  return {
    fdcId,
    description: label,
    name: label,
    servingG: 100,
    kcal: nutrientAmount(nutrients, NUTRIENT.kcal),
    proteinG: nutrientAmount(nutrients, NUTRIENT.proteinG),
    carbsG: nutrientAmount(nutrients, NUTRIENT.carbsG),
    fatG: nutrientAmount(nutrients, NUTRIENT.fatG),
    ...(brandOwner ? { brandOwner } : {}),
  };
}

function readFdcId(value: unknown): number | null {
  if (typeof value !== 'number' || !Number.isInteger(value) || value <= 0) {
    return null;
  }
  return value;
}

function readLabel(value: unknown): string {
  if (typeof value === 'string' && value.trim()) {
    return value.trim();
  }
  return 'Alimento sin nombre';
}

function readBrand(value: unknown): string | null {
  if (typeof value === 'string' && value.trim()) {
    return value.trim();
  }
  return null;
}

/** Primer candidato con valor válido; 0 si ninguno lo trae. */
function nutrientAmount(
  nutrients: UsdaNutrientRaw[],
  candidates: readonly NutrientKey[],
): number {
  for (const { id, number, factor = 1 } of candidates) {
    const match =
      nutrients.find((nutrient) => nutrient.nutrientId === id) ??
      nutrients.find((nutrient) => nutrient.nutrientNumber === number);
    const raw = match?.value ?? match?.amount;
    if (typeof raw === 'number' && Number.isFinite(raw) && raw >= 0) {
      return Math.round(raw * factor * 100) / 100;
    }
  }
  return 0;
}
