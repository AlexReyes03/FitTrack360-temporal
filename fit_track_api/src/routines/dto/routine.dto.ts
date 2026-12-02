import { ApiProperty, ApiPropertyOptional, PartialType } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsDateString,
  IsInt,
  IsNotEmpty,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';
import {
  MAX_ID_LENGTH,
  ROUTINE_LIMITS,
} from '../../common/validation/training-limits';

const L = ROUTINE_LIMITS;

export class RoutineExerciseDto {
  @ApiProperty({ maxLength: MAX_ID_LENGTH })
  @IsString()
  @IsNotEmpty()
  @MaxLength(MAX_ID_LENGTH)
  exerciseId!: string;
  @ApiProperty({ minimum: 1, maximum: L.maxPosition })
  @IsInt()
  @Min(1)
  @Max(L.maxPosition)
  position!: number;
  @ApiProperty({ minimum: 1, maximum: L.maxTargetSets })
  @IsInt()
  @Min(1)
  @Max(L.maxTargetSets)
  targetSets!: number;
  @ApiProperty({ minimum: 1, maximum: L.maxTargetReps })
  @IsInt()
  @Min(1)
  @Max(L.maxTargetReps)
  targetReps!: number;
}
export class CreateRoutineDto {
  @ApiProperty({ maxLength: L.maxNameLength })
  @IsString()
  @IsNotEmpty()
  @Matches(/\S/)
  @MaxLength(L.maxNameLength)
  name!: string;
  @ApiProperty({ type: [RoutineExerciseDto], maxItems: L.maxExercises })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(L.maxExercises)
  @ValidateNested({ each: true })
  @Type(() => RoutineExerciseDto)
  exercises!: RoutineExerciseDto[];
}
export class UpdateRoutineDto extends PartialType(CreateRoutineDto) {}
export class StartRoutineDto {
  @ApiPropertyOptional({
    description: 'Inicio ISO 8601; si se omite se usa la fecha actual.',
  })
  @IsOptional()
  @IsDateString()
  startedAt?: string;
}
