import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsDateString, IsOptional } from 'class-validator';
import { PageQueryDto } from '../../common/pagination/page-query.dto';

/** Listado paginado de comidas (AUD-07), opcionalmente acotado por `eatenAt`. */
export class MealQueryDto extends PageQueryDto {
  @ApiPropertyOptional({
    description:
      'Solo comidas con eatenAt mayor o igual a esta fecha (ISO 8601)',
    example: '2026-11-04T06:00:00.000Z',
  })
  @IsOptional()
  @IsDateString({}, { message: 'from debe ser una fecha ISO 8601 válida' })
  from?: string;

  @ApiPropertyOptional({
    description:
      'Solo comidas con eatenAt menor o igual a esta fecha (ISO 8601)',
    example: '2026-11-05T05:59:59.999Z',
  })
  @IsOptional()
  @IsDateString({}, { message: 'to debe ser una fecha ISO 8601 válida' })
  to?: string;
}
