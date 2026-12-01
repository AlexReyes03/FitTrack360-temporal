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
  Res,
  UnauthorizedException,
  UseGuards,
} from '@nestjs/common';
import type { Response } from 'express';
import {
  ApiAcceptedResponse,
  ApiBearerAuth,
  ApiCreatedResponse,
  ApiNoContentResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiParam,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import {
  JwtAuthGuard,
  type AuthenticatedRequest,
} from '../auth/jwt-auth.guard';
import { AccountDeletionPendingDto } from './dto/account-deletion.dto';
import { ConsentDto } from './dto/consent.dto';
import { ConsentStatusResponseDto } from './dto/consent-status.dto';
import { UserExportResponseDto } from './dto/user-export.dto';
import { PrivacyService } from './privacy.service';

const pendingIdentityResponse = {
  type: AccountDeletionPendingDto,
  description:
    'Datos eliminados; la identidad de Firebase quedó pendiente de borrado (QA-06)',
};

/** 204 sin cuerpo si todo se borró; 202 con el estado si la identidad sigue pendiente. */
async function respondDeletion(
  res: Response,
  deletion: Promise<{ identityDeletion: 'completed' | 'pending' }>,
): Promise<AccountDeletionPendingDto | undefined> {
  const result = await deletion;
  if (result.identityDeletion === 'completed') return undefined;
  res.status(HttpStatus.ACCEPTED);
  return { identityDeletion: 'pending' };
}

@ApiTags('privacy')
@Controller('privacy')
export class PrivacyController {
  constructor(private readonly privacy: PrivacyService) {}

  private user(req: AuthenticatedRequest): string {
    if (!req.user?.sub) throw new UnauthorizedException('Token requerido');
    return req.user.sub;
  }

  @Get('notice')
  @ApiOperation({ summary: 'Aviso de privacidad público' })
  @ApiOkResponse({ description: 'Versión y secciones del aviso' })
  notice() {
    return this.privacy.notice();
  }

  @Post(':userId/consent')
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @ApiOperation({ summary: 'Registra el consentimiento del propio usuario' })
  @ApiParam({ name: 'userId' })
  @ApiCreatedResponse({ description: 'Consentimiento registrado' })
  @ApiNotFoundResponse({
    description: 'Usuario ajeno o versión inválida (Regla S4: 404)',
  })
  @ApiUnauthorizedResponse({ description: 'Token ausente o inválido (401)' })
  consent(
    @Req() req: AuthenticatedRequest,
    @Param('userId') userId: string,
    @Body() dto: ConsentDto,
  ) {
    return this.privacy.consent(this.user(req), userId, dto);
  }

  @Get(':userId/export')
  @ApiOperation({
    summary: 'Exportación legacy; preferir GET /users/me/export',
    deprecated: true,
  })
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @ApiParam({ name: 'userId' })
  @ApiOkResponse({ type: UserExportResponseDto })
  @ApiNotFoundResponse({
    description: 'Usuario ajeno o inexistente (Regla S4: 404)',
  })
  @ApiUnauthorizedResponse({ description: 'Token ausente o inválido (401)' })
  exportData(
    @Req() req: AuthenticatedRequest,
    @Param('userId') userId: string,
  ): Promise<UserExportResponseDto> {
    return this.privacy.exportData(
      this.user(req),
      userId,
    ) as Promise<UserExportResponseDto>;
  }

  @Delete(':userId')
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiOperation({
    summary: 'Eliminación legacy; preferir DELETE /users/me',
    deprecated: true,
  })
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @ApiParam({ name: 'userId' })
  @ApiNoContentResponse({ description: 'Cuenta eliminada' })
  @ApiAcceptedResponse(pendingIdentityResponse)
  @ApiNotFoundResponse({
    description: 'Usuario ajeno o inexistente (Regla S4: 404)',
  })
  @ApiUnauthorizedResponse({ description: 'Token ausente o inválido (401)' })
  remove(
    @Req() req: AuthenticatedRequest,
    @Param('userId') userId: string,
    @Res({ passthrough: true }) res: Response,
  ) {
    return respondDeletion(
      res,
      this.privacy.removeAccount(this.user(req), userId),
    );
  }
}

@ApiTags('users')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('users/me')
export class MePrivacyController {
  constructor(private readonly privacy: PrivacyService) {}

  @Get('privacy-consent')
  @ApiOperation({
    summary: 'Consentimiento del aviso de privacidad registrado por el usuario',
  })
  @ApiOkResponse({ type: ConsentStatusResponseDto })
  @ApiUnauthorizedResponse({ description: 'Token ausente o inválido (401)' })
  consentStatus(
    @Req() req: AuthenticatedRequest,
  ): Promise<ConsentStatusResponseDto> {
    const userId = req.user?.sub;
    if (!userId) throw new UnauthorizedException('Token requerido');
    return this.privacy.consentStatus(userId);
  }

  @Get('export')
  @ApiOperation({
    summary: 'Exporta los datos del usuario autenticado sin secretos',
  })
  @ApiOkResponse({ type: UserExportResponseDto })
  @ApiUnauthorizedResponse({ description: 'Token ausente o inválido (401)' })
  exportData(@Req() req: AuthenticatedRequest): Promise<UserExportResponseDto> {
    const userId = req.user?.sub;
    if (!userId) throw new UnauthorizedException('Token requerido');
    return this.privacy.exportData(
      userId,
      userId,
    ) as Promise<UserExportResponseDto>;
  }

  @Delete()
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiOperation({ summary: 'Elimina la cuenta del usuario autenticado' })
  @ApiNoContentResponse({ description: 'Cuenta eliminada' })
  @ApiAcceptedResponse(pendingIdentityResponse)
  @ApiUnauthorizedResponse({ description: 'Token ausente o inválido (401)' })
  remove(
    @Req() req: AuthenticatedRequest,
    @Res({ passthrough: true }) res: Response,
  ) {
    const userId = req.user?.sub;
    if (!userId) throw new UnauthorizedException('Token requerido');
    return respondDeletion(res, this.privacy.removeAccount(userId, userId));
  }
}
