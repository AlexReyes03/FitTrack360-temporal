import { Injectable, NotFoundException } from '@nestjs/common';
import type { DevicePlatform, DeviceToken } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import type { DeviceTokenResponseDto } from './dto/device-token-response.dto';
import type { RegisterDeviceTokenDto } from './dto/register-device-token.dto';

function toDeviceTokenResponse(record: DeviceToken): DeviceTokenResponseDto {
  return {
    id: record.id,
    platform: record.platform,
    label: record.deviceLabel,
    lastSeenAt: record.lastSeenAt.toISOString(),
    createdAt: record.createdAt.toISOString(),
    updatedAt: record.updatedAt.toISOString(),
  };
}

@Injectable()
export class DeviceTokensService {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Registra o actualiza el token FCM del dispositivo (regla I-14, AUD-09).
   *
   * Un token FCM identifica una instalación de la app en un dispositivo, no a
   * una persona. Si el token ya pertenecía a otro usuario, pasa al usuario que
   * llama: es el caso de un teléfono compartido en el que alguien cierra
   * sesión y otra persona la inicia. El cambio de dueño es intencional:
   * - Solo el dueño actual recibe sus pushes, incluidas las alertas de
   *   seguridad (`NEW_LOGIN`, `PASSWORD_CHANGED`), porque el envío lee los
   *   tokens por `userId`.
   * - Al reasignarse se borra la etiqueta del dueño anterior para no filtrarla.
   * - La app da de baja el token (`POST /notifications/devices/revoke`) al
   *   cerrar sesión, antes de invalidar la sesión de Firebase. La
   *   reasignación cubre el caso en que esa baja no llegó (sin red).
   * Conocer el valor del token sin tener el dispositivo es poco probable; aun
   * así, quien lo registra solo puede recibir pushes, no leer datos de otro.
   */
  async register(
    userId: string,
    dto: RegisterDeviceTokenDto,
  ): Promise<DeviceTokenResponseDto> {
    const now = new Date();

    const device = await this.prisma.$transaction(async (tx) => {
      const existing = await tx.deviceToken.findUnique({
        where: { token: dto.token },
        select: { userId: true },
      });
      const reassigned = existing !== null && existing.userId !== userId;

      const updateData: {
        userId: string;
        platform: DevicePlatform;
        lastSeenAt: Date;
        deviceLabel?: string | null;
      } = {
        userId,
        platform: dto.platform,
        lastSeenAt: now,
      };

      if (dto.label !== undefined) {
        updateData.deviceLabel = dto.label;
      } else if (reassigned) {
        updateData.deviceLabel = null;
      }

      const upserted = await tx.deviceToken.upsert({
        where: { token: dto.token },
        create: {
          userId,
          token: dto.token,
          platform: dto.platform,
          deviceLabel: dto.label ?? null,
          lastSeenAt: now,
        },
        update: updateData,
      });

      if (dto.previousToken && dto.previousToken !== dto.token) {
        await tx.deviceToken.deleteMany({
          where: {
            token: dto.previousToken,
            userId,
          },
        });
      }

      return upserted;
    });

    return toDeviceTokenResponse(device);
  }

  async findAll(userId: string): Promise<DeviceTokenResponseDto[]> {
    const devices = await this.prisma.deviceToken.findMany({
      where: { userId },
      orderBy: { lastSeenAt: 'desc' },
    });
    return devices.map(toDeviceTokenResponse);
  }

  async findOne(userId: string, id: string): Promise<DeviceTokenResponseDto> {
    const device = await this.prisma.deviceToken.findFirst({
      where: { id, userId },
    });
    if (!device) {
      throw new NotFoundException('Dispositivo no encontrado');
    }
    return toDeviceTokenResponse(device);
  }

  async removeById(userId: string, id: string): Promise<void> {
    const deleted = await this.prisma.deviceToken.deleteMany({
      where: { id, userId },
    });
    if (deleted.count === 0) {
      throw new NotFoundException('Dispositivo no encontrado');
    }
  }

  /**
   * Baja idempotente por valor del token. Solo borra la fila si el token es
   * del usuario que llama (S4): una baja tardía del dueño anterior no quita
   * el token al usuario que lo tomó después (I-14).
   */
  async revokeByToken(userId: string, token: string): Promise<void> {
    await this.prisma.deviceToken.deleteMany({
      where: { token, userId },
    });
  }
}
