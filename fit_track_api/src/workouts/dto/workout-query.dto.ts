import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsDateString, IsOptional } from 'class-validator';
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
  @IsOptional()
  @IsDateString({}, { message: 'to debe ser una fecha ISO 8601 válida' })
  to?: string;
}
