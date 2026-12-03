import { ApiProperty } from '@nestjs/swagger';
import { PageMetaDto } from '../../common/pagination/page-query.dto';
import { WorkoutResponseDto } from './workout-response.dto';

/** Página del historial: mismo sobre que `ExercisePageResponseDto`. */
export class WorkoutPageResponseDto extends PageMetaDto {
  @ApiProperty({
    description:
      'Sesiones de la página, de la más reciente a la más antigua (startedAt desc, id desc)',
    type: [WorkoutResponseDto],
  })
  items!: WorkoutResponseDto[];
}
