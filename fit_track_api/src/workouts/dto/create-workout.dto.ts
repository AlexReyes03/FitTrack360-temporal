import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsDateString,
  IsNotEmpty,
  IsOptional,
  IsString,
  MaxLength,
  ValidateNested,
} from 'class-validator';
import {
  MAX_ID_LENGTH,
  WORKOUT_LIMITS,
} from '../../common/validation/training-limits';
import { CreateWorkoutSetDto } from './create-workout-set.dto';

export class CreateWorkoutDto {
  @ApiPropertyOptional({ description: 'Rutina de origen del mismo usuario' })
  @IsOptional()
  @IsString()
  @IsNotEmpty()
  @MaxLength(MAX_ID_LENGTH)
  routineId?: string;

  @ApiProperty({
    description: 'Fecha y hora de inicio de la sesión en formato ISO 8601',
    example: '2026-11-04T10:00:00.000Z',
  })
  @IsNotEmpty({ message: 'startedAt es obligatorio' })
  @IsDateString({}, { message: 'startedAt debe ser una fecha ISO 8601 válida' })
  startedAt!: string;

  @ApiPropertyOptional({
    description: 'Fecha y hora de término de la sesión en formato ISO 8601',
    example: '2026-11-04T11:15:00.000Z',
  })
  @IsOptional()
  @IsDateString({}, { message: 'endedAt debe ser una fecha ISO 8601 válida' })
  endedAt?: string;

  @ApiPropertyOptional({
    description:
      'Ubicación aproximada o zona escrita por la persona. No exige GPS.',
    example: 'Gimnasio del campus',
    maxLength: WORKOUT_LIMITS.maxLocationLength,
  })
  @IsOptional()
  @IsString({ message: 'location debe ser una cadena de texto' })
  @MaxLength(WORKOUT_LIMITS.maxLocationLength, {
    message: `location no puede exceder ${WORKOUT_LIMITS.maxLocationLength} caracteres`,
  })
  location?: string;

  @ApiPropertyOptional({
    description:
      'Notas u observaciones personales sobre la sesión de entrenamiento',
    example: 'Buen progreso en sentadillas, descanso de 90s entre series.',
    maxLength: WORKOUT_LIMITS.maxNotesLength,
  })
  @IsOptional()
  @IsString({ message: 'notes debe ser una cadena de texto' })
  @MaxLength(WORKOUT_LIMITS.maxNotesLength, {
    message: `notes no puede exceder ${WORKOUT_LIMITS.maxNotesLength} caracteres`,
  })
  notes?: string;

  @ApiPropertyOptional({
    description: 'Series de la sesión, en el orden en que se ejecutaron',
    type: [CreateWorkoutSetDto],
    maxItems: WORKOUT_LIMITS.maxSets,
  })
  @IsOptional()
  @IsArray({ message: 'sets debe ser un arreglo de series' })
  @ArrayMaxSize(WORKOUT_LIMITS.maxSets, {
    message: `sets no puede tener más de ${WORKOUT_LIMITS.maxSets} series`,
  })
  @ValidateNested({ each: true })
  @Type(() => CreateWorkoutSetDto)
  sets?: CreateWorkoutSetDto[];
}
