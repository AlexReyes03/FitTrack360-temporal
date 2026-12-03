import { BadRequestException } from '@nestjs/common';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, Max, Min } from 'class-validator';

/** Mismos límites que el catálogo de ejercicios (`ExerciseQueryDto`). */
export const DEFAULT_PAGE = 1;
export const DEFAULT_PAGE_SIZE = 20;
export const MAX_PAGE_SIZE = 100;

/**
 * Paginación por página y tamaño (AUD-07). Un `pageSize` mayor que
 * [MAX_PAGE_SIZE] responde 400; no se recorta en silencio.
 */
export class PageQueryDto {
  @ApiPropertyOptional({
    description: 'Número de página (empieza en 1)',
    example: DEFAULT_PAGE,
    default: DEFAULT_PAGE,
    minimum: 1,
  })
  @IsOptional()
  @Type(() => Number)
  @IsInt({ message: 'page debe ser un número entero' })
  @Min(1, { message: 'page debe ser mayor o igual a 1' })
  page?: number;

  @ApiPropertyOptional({
    description: 'Cantidad de registros por página',
    example: DEFAULT_PAGE_SIZE,
    default: DEFAULT_PAGE_SIZE,
    minimum: 1,
    maximum: MAX_PAGE_SIZE,
  })
  @IsOptional()
  @Type(() => Number)
  @IsInt({ message: 'pageSize debe ser un número entero' })
  @Min(1, { message: 'pageSize debe ser mayor o igual a 1' })
  @Max(MAX_PAGE_SIZE, { message: `pageSize no puede exceder ${MAX_PAGE_SIZE}` })
  pageSize?: number;
}

export interface PageWindow {
  page: number;
  pageSize: number;
  skip: number;
}

export function resolvePage(query: PageQueryDto): PageWindow {
  const page = query.page ?? DEFAULT_PAGE;
  const pageSize = query.pageSize ?? DEFAULT_PAGE_SIZE;
  return { page, pageSize, skip: (page - 1) * pageSize };
}

/**
 * Rango opcional `from`/`to` (ISO 8601) de un listado. Lanza 400 si `from` es
 * posterior a `to`. El formato ya lo validó el DTO.
 */
export function resolveListRange(
  from: string | undefined,
  to: string | undefined,
): { gte?: Date; lte?: Date } | undefined {
  if (from === undefined && to === undefined) return undefined;
  const range: { gte?: Date; lte?: Date } = {};
  if (from !== undefined) range.gte = new Date(from);
  if (to !== undefined) range.lte = new Date(to);
  if (range.gte && range.lte && range.gte > range.lte) {
    throw new BadRequestException(
      'La fecha inicial (from) no puede ser posterior a la fecha final (to)',
    );
  }
  return range;
}

/** Metadatos comunes de una página, igual que `ExercisePageResponseDto`. */
export abstract class PageMetaDto {
  @ApiProperty({
    description: 'Total que coincide con el filtro, no solo esta página',
    example: 42,
  })
  total!: number;

  @ApiProperty({ description: 'Página actual (empieza en 1)', example: 1 })
  page!: number;

  @ApiProperty({ description: 'Tamaño de página aplicado', example: 20 })
  pageSize!: number;
}
