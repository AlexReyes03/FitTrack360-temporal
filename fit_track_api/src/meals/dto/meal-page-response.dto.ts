import { ApiProperty } from '@nestjs/swagger';
import { PageMetaDto } from '../../common/pagination/page-query.dto';
import { MealResponseDto } from './meal-response.dto';

/** Página de comidas: mismo sobre que `ExercisePageResponseDto`. */
export class MealPageResponseDto extends PageMetaDto {
  @ApiProperty({
    description:
      'Comidas de la página, de la más reciente a la más antigua (eatenAt desc, id desc)',
    type: [MealResponseDto],
  })
  items!: MealResponseDto[];
}
