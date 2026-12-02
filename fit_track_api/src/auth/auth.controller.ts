import {
  Body,
  Controller,
  Headers,
  HttpCode,
  Post,
  UnauthorizedException,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiNoContentResponse,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
  ApiTooManyRequestsResponse,
} from '@nestjs/swagger';
import {
  AuthRateLimit,
  RegisterRateLimit,
} from '../common/rate-limit/rate-limit.module';
import { AuthService } from './auth.service';
import { AuthUserDto } from './dto/auth-response.dto';
import { RegisterDto } from './dto/register.dto';

@ApiTags('auth')
@AuthRateLimit()
@Controller('auth')
export class AuthController {
  constructor(private readonly authService: AuthService) {}

  @Post('register')
  @RegisterRateLimit()
  @HttpCode(201)
  @ApiBearerAuth()
  @ApiOperation({
    summary:
      'Sincroniza un usuario nuevo de Firebase Auth con PostgreSQL (Bearer = ID token)',
  })
  @ApiOkResponse({ type: AuthUserDto })
  @ApiTooManyRequestsResponse({
    description:
      'Límite por IP superado (RATE_LIMIT_AUTH_REGISTER por ventana). Código TOO_MANY_REQUESTS.',
  })
  register(
    @Headers('authorization') authorization: string | undefined,
    @Body() dto: RegisterDto,
  ): Promise<AuthUserDto> {
    return this.authService.register(this.extractBearer(authorization), dto);
  }

  @Post('session')
  @HttpCode(200)
  @ApiBearerAuth()
  @ApiOperation({
    summary:
      'Resuelve el User de PostgreSQL tras login Firebase (Bearer = ID token)',
  })
  @ApiOkResponse({ type: AuthUserDto })
  @ApiTooManyRequestsResponse({
    description:
      'Límite por IP superado (RATE_LIMIT_AUTH por ventana). Código TOO_MANY_REQUESTS.',
  })
  session(
    @Headers('authorization') authorization: string | undefined,
    @Headers('user-agent') userAgent?: string,
    @Headers('x-device-label') deviceLabel?: string,
  ): Promise<AuthUserDto> {
    return this.authService.session(this.extractBearer(authorization), {
      userAgent,
      deviceLabel,
    });
  }

  @Post('password-changed')
  @HttpCode(204)
  @ApiBearerAuth()
  @ApiOperation({
    summary:
      'Sincroniza el cambio de contraseña confirmado en Firebase Auth y registra la notificación de seguridad',
  })
  @ApiNoContentResponse()
  confirmPasswordChanged(
    @Headers('authorization') authorization: string | undefined,
  ): Promise<void> {
    return this.authService.confirmPasswordChanged(
      this.extractBearer(authorization),
    );
  }

  @Post('logout')
  @HttpCode(204)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Revoca refresh tokens de Firebase para el UID del Bearer',
  })
  @ApiNoContentResponse()
  logout(
    @Headers('authorization') authorization: string | undefined,
  ): Promise<void> {
    return this.authService.logout(this.extractBearer(authorization));
  }

  private extractBearer(authorization: string | undefined): string {
    if (!authorization?.startsWith('Bearer ')) {
      throw new UnauthorizedException('Token requerido');
    }
    return authorization.slice('Bearer '.length);
  }
}
