import { ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsDateString,
  IsDefined,
  IsOptional,
  IsString,
  ValidateIf,
} from 'class-validator';
import { PageQueryDto } from '../../common/pagination/page-query.dto';

/** Historial paginado (AUD-07), opcionalmente acotado por `startedAt`. */
export class WorkoutQueryDto extends PageQueryDto {
  @ApiPropertyOptional({
    description:
      'Solo sesiones con startedAt mayor o igual a esta fecha (ISO 8601)',
    example: '2026-11-01T00:00:00.000Z',
  })
  @IsOptional()
  @IsDateString({}, { message: 'from debe ser una fecha ISO 8601 válida' })
  from?: string;

  @ApiPropertyOptional({
    description:
      'Solo sesiones con startedAt menor o igual a esta fecha (ISO 8601)',
    example: '2026-11-30T23:59:59.999Z',
  })
  @ValidateIf(
    (query: WorkoutQueryDto) =>
      query.to !== undefined || query.toId !== undefined,
  )
  @IsDefined({ message: 'to es obligatorio cuando se envía toId' })
  @IsDateString({}, { message: 'to debe ser una fecha ISO 8601 válida' })
  to?: string;

  @ApiPropertyOptional({
    description:
      'Desempate del cursor junto con `to`: solo sesiones con id menor que este (orden startedAt desc, id desc)',
    example: 'clx0a1b2c3d4e5f6g7h8i9j0k',
  })
  @IsOptional()
  @IsString({ message: 'toId debe ser texto' })
  toId?: string;
}
