import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Post,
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
import { DeviceTokensService } from './device-tokens.service';
import { DeviceTokenResponseDto } from './dto/device-token-response.dto';
import { RegisterDeviceTokenDto } from './dto/register-device-token.dto';
import { RevokeDeviceTokenDto } from './dto/revoke-device-token.dto';

@ApiTags('notifications')
@ApiBearerAuth()
@UseGuards(FirebaseAuthGuard)
@Controller('notifications/devices')
export class DeviceTokensController {
  constructor(private readonly deviceTokens: DeviceTokensService) {}

  private requireUserId(req: AuthenticatedRequest): string {
    if (!req.user?.sub) {
      throw new UnauthorizedException('Token requerido');
    }
    return req.user.sub;
  }

  @Post()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary:
      'Registra, reasigna o rota un token FCM para el usuario autenticado',
    description:
      'Operación idempotente (200 OK). Reasigna el token al actor actual si pertenecía a otro usuario, opcionalmente revoca previousToken de forma atómica y nunca devuelve el token FCM crudo.',
  })
  @ApiOkResponse({
    description:
      'Dispositivo registrado o actualizado (sin exponer el token FCM crudo).',
    type: DeviceTokenResponseDto,
  })
  @ApiBadRequestResponse({
    description:
      'Payload inválido, plataforma desconocida o campos no permitidos (400).',
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  register(
    @Req() req: AuthenticatedRequest,
    @Body() dto: RegisterDeviceTokenDto,
  ): Promise<DeviceTokenResponseDto> {
    return this.deviceTokens.register(this.requireUserId(req), dto);
  }

  @Post('revoke')
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiOperation({
    summary:
      'Revoca un token FCM por valor en el cuerpo si pertenece al usuario autenticado',
  })
  @ApiNoContentResponse({
    description:
      'Operación idempotente: elimina el token si pertenece al actor sin revelar existencia.',
  })
  @ApiBadRequestResponse({
    description: 'Token con formato inválido o campos no permitidos (400).',
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  revokeByToken(
    @Req() req: AuthenticatedRequest,
    @Body() dto: RevokeDeviceTokenDto,
  ): Promise<void> {
    return this.deviceTokens.revokeByToken(this.requireUserId(req), dto.token);
  }

  @Get()
  @ApiOperation({
    summary: 'Lista los dispositivos push registrados del usuario autenticado',
  })
  @ApiOkResponse({
    description:
      'Lista de dispositivos push del usuario autenticado ordenados por última actividad.',
    type: [DeviceTokenResponseDto],
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  findAll(@Req() req: AuthenticatedRequest): Promise<DeviceTokenResponseDto[]> {
    return this.deviceTokens.findAll(this.requireUserId(req));
  }

  @Get(':id')
  @ApiOperation({
    summary: 'Obtiene un dispositivo registrado del usuario autenticado',
  })
  @ApiParam({
    name: 'id',
    description: 'Identificador UUID del dispositivo registrado.',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  @ApiOkResponse({
    description: 'Dispositivo encontrado perteneciente al usuario autenticado.',
    type: DeviceTokenResponseDto,
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  @ApiNotFoundResponse({
    description:
      'Dispositivo no encontrado o perteneciente a otro usuario (Regla S4: 404).',
  })
  findOne(
    @Req() req: AuthenticatedRequest,
    @Param('id') id: string,
  ): Promise<DeviceTokenResponseDto> {
    return this.deviceTokens.findOne(this.requireUserId(req), id);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiOperation({
    summary: 'Revoca un dispositivo por id verificando propiedad del actor',
  })
  @ApiParam({
    name: 'id',
    description: 'Identificador UUID del dispositivo registrado.',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  @ApiNoContentResponse({
    description: 'Dispositivo revocado correctamente.',
  })
  @ApiUnauthorizedResponse({
    description: 'Token Bearer ausente o inválido (401).',
  })
  @ApiNotFoundResponse({
    description:
      'Dispositivo no encontrado o perteneciente a otro usuario (Regla S4: 404).',
  })
  removeById(
    @Req() req: AuthenticatedRequest,
    @Param('id') id: string,
  ): Promise<void> {
    return this.deviceTokens.removeById(this.requireUserId(req), id);
  }
}
