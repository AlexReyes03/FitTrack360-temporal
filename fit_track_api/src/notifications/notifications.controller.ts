import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Query,
  Req,
  UnauthorizedException,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiNoContentResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiParam,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import {
  FirebaseAuthGuard,
  type AuthenticatedRequest,
} from '../auth/firebase-auth.guard';
import { NotificationQueryDto } from './dto/notification-query.dto';
import {
  NotificationCountDto,
  NotificationPageDto,
  NotificationResponseDto,
} from './dto/notification-response.dto';
import { UpdateNotificationReadDto } from './dto/update-notification-read.dto';
import { NotificationsService } from './notifications.service';

@ApiTags('notifications')
@ApiBearerAuth()
@UseGuards(FirebaseAuthGuard)
@Controller('notifications')
export class NotificationsController {
  constructor(private readonly notifications: NotificationsService) {}

  private userId(req: AuthenticatedRequest): string {
    if (!req.user?.sub) throw new UnauthorizedException('Token requerido');
    return req.user.sub;
  }

  @Get()
  @ApiOperation({
    summary: 'Lista paginada de notificaciones propias',
    description:
      'Devuelve las notificaciones del usuario autenticado ordenadas de la más reciente a la más antigua, con filtros opcionales por estado de lectura (isRead), tipo (type) y paginación (page, pageSize).',
  })
  @ApiOkResponse({
    description: 'Página de notificaciones del usuario autenticado.',
    type: NotificationPageDto,
  })
  @ApiBadRequestResponse({
    description:
      'Parámetros de consulta inválidos, fuera de rango o no permitidos (400).',
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  findAll(
    @Req() req: AuthenticatedRequest,
    @Query() query: NotificationQueryDto,
  ) {
    return this.notifications.findAll(this.userId(req), query);
  }

  @Get('unread-count')
  @ApiOperation({
    summary: 'Obtiene el conteo de notificaciones no leídas',
  })
  @ApiOkResponse({
    description:
      'Cantidad de notificaciones pendientes de lectura del usuario autenticado.',
    type: NotificationCountDto,
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  unreadCount(@Req() req: AuthenticatedRequest) {
    return this.notifications.unreadCount(this.userId(req));
  }

  @Patch('read-all')
  @ApiOperation({
    summary: 'Marca todas las notificaciones pendientes como leídas',
    description:
      'Operación idempotente que marca como leídas únicamente las notificaciones no leídas del usuario autenticado y devuelve la cantidad afectada.',
  })
  @ApiOkResponse({
    description: 'Cantidad de notificaciones marcadas como leídas.',
    type: NotificationCountDto,
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  readAll(@Req() req: AuthenticatedRequest) {
    return this.notifications.readAll(this.userId(req));
  }

  @Delete()
  @ApiOperation({
    summary: 'Elimina todas las notificaciones del usuario autenticado',
    description:
      'Operación idempotente que elimina únicamente las notificaciones propias del usuario autenticado y devuelve la cantidad eliminada.',
  })
  @ApiOkResponse({
    description: 'Cantidad de notificaciones eliminadas.',
    type: NotificationCountDto,
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  removeAll(@Req() req: AuthenticatedRequest) {
    return this.notifications.removeAll(this.userId(req));
  }

  @Get(':id')
  @ApiOperation({
    summary: 'Obtiene una notificación propia por id',
  })
  @ApiParam({
    name: 'id',
    description: 'Identificador UUID de la notificación.',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  @ApiOkResponse({
    description: 'Notificación encontrada perteneciente al usuario.',
    type: NotificationResponseDto,
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  @ApiNotFoundResponse({
    description:
      'Notificación inexistente o perteneciente a otro usuario (Regla S4: 404).',
  })
  findOne(@Req() req: AuthenticatedRequest, @Param('id') id: string) {
    return this.notifications.findOne(this.userId(req), id);
  }

  @Patch(':id/read')
  @ApiOperation({
    summary: 'Actualiza el estado de lectura de una notificación propia',
  })
  @ApiParam({
    name: 'id',
    description: 'Identificador UUID de la notificación.',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  @ApiOkResponse({
    description: 'Notificación actualizada con el nuevo estado de lectura.',
    type: NotificationResponseDto,
  })
  @ApiBadRequestResponse({
    description:
      'Cuerpo inválido; se requiere { isRead: boolean } sin campos no permitidos (400).',
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  @ApiNotFoundResponse({
    description:
      'Notificación inexistente o perteneciente a otro usuario (Regla S4: 404).',
  })
  updateRead(
    @Req() req: AuthenticatedRequest,
    @Param('id') id: string,
    @Body() dto: UpdateNotificationReadDto,
  ) {
    return this.notifications.updateRead(this.userId(req), id, dto.isRead);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiOperation({
    summary: 'Elimina una notificación propia por id',
  })
  @ApiParam({
    name: 'id',
    description: 'Identificador UUID de la notificación.',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  @ApiNoContentResponse({
    description: 'Notificación eliminada correctamente.',
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  @ApiNotFoundResponse({
    description:
      'Notificación inexistente o perteneciente a otro usuario (Regla S4: 404).',
  })
  remove(@Req() req: AuthenticatedRequest, @Param('id') id: string) {
    return this.notifications.remove(this.userId(req), id);
  }
}
