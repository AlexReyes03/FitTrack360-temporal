import { ApiProperty } from '@nestjs/swagger';
import { IsBoolean } from 'class-validator';

export class UpdateNotificationReadDto {
  @ApiProperty({
    type: Boolean,
    description:
      'Nuevo estado de lectura para la notificación (true = leída, false = no leída).',
    example: true,
  })
  @IsBoolean()
  isRead!: boolean;
}
