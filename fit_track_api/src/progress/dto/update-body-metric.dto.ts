import { ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsDateString,
  IsNumber,
  IsOptional,
  IsPositive,
  Max,
  Min,
  ValidateIf,
} from 'class-validator';
import { BODY_METRIC_LIMITS } from '../../common/validation/training-limits';
import { IsNotFutureDate } from '../validators/not-future-date.validator';

export class UpdateBodyMetricDto {
  @ApiPropertyOptional({
    description:
      'Fecha y hora de la medición biométrica en formato ISO 8601 (no futura)',
    example: '2026-11-10T07:30:00.000Z',
    format: 'date-time',
  })
  @ValidateIf((_, value) => value !== undefined)
  @IsDateString(
    { strict: true },
    { message: 'measuredAt debe ser una fecha ISO 8601 válida' },
  )
  @IsNotFutureDate({ message: 'measuredAt no puede ser una fecha futura' })
  measuredAt?: string;

  @ApiPropertyOptional({
    description: 'Peso corporal en kilogramos (mayor a 0, máximo 500)',
    example: 73.8,
    minimum: 0,
    exclusiveMinimum: true,
    maximum: BODY_METRIC_LIMITS.maxWeightKg,
  })
  @ValidateIf((_, value) => value !== undefined)
  @IsNumber(
    { allowNaN: false, allowInfinity: false },
    { message: 'weightKg debe ser un número válido' },
  )
  @IsPositive({ message: 'weightKg debe ser estrictamente mayor a 0' })
  @Max(BODY_METRIC_LIMITS.maxWeightKg, {
    message: `weightKg no puede exceder ${BODY_METRIC_LIMITS.maxWeightKg} kg`,
  })
  weightKg?: number;

  @ApiPropertyOptional({
    description: 'Porcentaje de grasa corporal (mayor o igual a 0, máximo 100)',
    example: 17.9,
    minimum: 0,
    maximum: BODY_METRIC_LIMITS.maxBodyFatPercent,
    nullable: true,
    type: Number,
  })
  @IsOptional()
  @IsNumber(
    { allowNaN: false, allowInfinity: false },
    { message: 'bodyFatPercent debe ser un número válido' },
  )
  @Min(0, { message: 'bodyFatPercent debe ser mayor o igual a 0' })
  @Max(BODY_METRIC_LIMITS.maxBodyFatPercent, {
    message: `bodyFatPercent no puede exceder ${BODY_METRIC_LIMITS.maxBodyFatPercent}`,
  })
  bodyFatPercent?: number | null;

  @ApiPropertyOptional({
    description: 'Medida de cintura en centímetros (de 0 a 300)',
    example: 80.5,
    minimum: 0,
    maximum: BODY_METRIC_LIMITS.maxWaistCm,
    nullable: true,
    type: Number,
  })
  @IsOptional()
  @IsNumber(
    { allowNaN: false, allowInfinity: false },
    { message: 'waistCm debe ser un número válido' },
  )
  @Min(0, { message: 'waistCm debe ser mayor o igual a 0' })
  @Max(BODY_METRIC_LIMITS.maxWaistCm, {
    message: `waistCm no puede exceder ${BODY_METRIC_LIMITS.maxWaistCm} cm`,
  })
  waistCm?: number | null;
}
