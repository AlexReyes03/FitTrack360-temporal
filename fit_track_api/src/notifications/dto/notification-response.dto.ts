import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Notification, NotificationType } from '@prisma/client';
import { NOTIFICATION_TYPES } from './notification-query.dto';

export class NotificationResponseDto {
  @ApiProperty({
    format: 'uuid',
    description: 'Identificador único de la notificación.',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  id!: string;

  @ApiProperty({
    enum: NOTIFICATION_TYPES,
    enumName: 'NotificationTypeQuery',
    description: 'Tipo de notificación en formato snake_case.',
    example: 'new_login',
  })
  type!: string;

  @ApiProperty({
    description: 'Título breve del aviso mostrado al usuario.',
    example: 'Nuevo inicio de sesión detectado',
  })
  title!: string;

  @ApiProperty({
    description: 'Contenido descriptivo de la notificación.',
    example:
      'Se inició sesión en tu cuenta desde un dispositivo o acceso nuevo.',
  })
  body!: string;

  @ApiProperty({
    description: 'Indica si el usuario ya marcó la notificación como leída.',
    example: false,
  })
  isRead!: boolean;

  @ApiPropertyOptional({
    type: String,
    format: 'date-time',
    nullable: true,
    description:
      'Fecha y hora UTC en que se marcó como leída, o null si sigue pendiente.',
    example: '2026-11-30T18:30:00.000Z',
  })
  readAt!: Date | null;

  @ApiPropertyOptional({
    type: String,
    nullable: true,
    description: 'Ruta interna opcional para deep-link en la app móvil.',
    example: '/app/perfil',
  })
  targetRoute!: string | null;

  @ApiProperty({
    type: String,
    format: 'date-time',
    description: 'Fecha y hora UTC de creación de la notificación.',
    example: '2026-11-30T18:00:00.000Z',
  })
  createdAt!: Date;

  static fromRow(row: Notification): NotificationResponseDto {
    return {
      id: row.id,
      type: row.type.toLowerCase(),
      title: row.title,
      body: row.body,
      isRead: row.isRead,
      readAt: row.readAt,
      targetRoute: row.targetRoute,
      createdAt: row.createdAt,
    };
  }
}

export const prismaNotificationType = (value: string): NotificationType =>
  value.toUpperCase() as NotificationType;

export class NotificationPageDto {
  @ApiProperty({
    type: [NotificationResponseDto],
    description:
      'Notificaciones de la página actual ordenadas de la más reciente a la más antigua.',
  })
  items!: NotificationResponseDto[];

  @ApiProperty({
    description: 'Total de notificaciones que coinciden con el filtro.',
    example: 12,
  })
  total!: number;

  @ApiProperty({
    description: 'Número de página consultada (base 1).',
    example: 1,
  })
  page!: number;

  @ApiProperty({
    description: 'Tamaño máximo de página aplicado.',
    example: 20,
  })
  pageSize!: number;
}

export class NotificationCountDto {
  @ApiProperty({
    description: 'Cantidad de notificaciones contadas o afectadas.',
    example: 3,
  })
  count!: number;
}
