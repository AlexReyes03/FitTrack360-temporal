import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { DevicePlatform } from '@prisma/client';

/**
 * Representación pública de un dispositivo registrado.
 * Omite el valor crudo del token FCM para evitar exposiciones innecesarias (I-02).
 */
export class DeviceTokenResponseDto {
  @ApiProperty({
    format: 'uuid',
    description: 'Identificador único del registro de dispositivo.',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  id!: string;

  @ApiProperty({
    enum: DevicePlatform,
    enumName: 'DevicePlatform',
    description: 'Plataforma del dispositivo móvil registrado.',
    example: DevicePlatform.android,
  })
  platform!: DevicePlatform;

  @ApiPropertyOptional({
    type: String,
    nullable: true,
    description: 'Etiqueta opcional asignada al dispositivo.',
    example: 'Pixel 8',
  })
  label!: string | null;

  @ApiProperty({
    format: 'date-time',
    description: 'Última fecha y hora UTC de actividad del dispositivo.',
    example: '2026-11-30T18:10:00.000Z',
  })
  lastSeenAt!: string;

  @ApiProperty({
    format: 'date-time',
    description: 'Fecha y hora UTC de alta del dispositivo.',
    example: '2026-11-30T18:00:00.000Z',
  })
  createdAt!: string;

  @ApiProperty({
    format: 'date-time',
    description: 'Fecha y hora UTC de la última actualización del registro.',
    example: '2026-11-30T18:10:00.000Z',
  })
  updatedAt!: string;
}
