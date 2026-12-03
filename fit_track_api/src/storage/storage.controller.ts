import {
  BadRequestException,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  Post,
  Req,
  Res,
  StreamableFile,
  UnauthorizedException,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import {
  ApiBearerAuth,
  ApiConsumes,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
} from '@nestjs/swagger';
import type { Response } from 'express';
import {
  JwtAuthGuard,
  type AuthenticatedRequest,
} from '../auth/jwt-auth.guard';
import { UploadUserRateLimit } from '../common/rate-limit/rate-limit.module';
import { downloadHeaders } from './download-headers';
import { StoredFileDto } from './dto/stored-file.dto';
import { StorageService } from './storage.service';

const MAX_FILE_SIZE_BYTES = 10 * 1024 * 1024;

@ApiTags('storage')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('storage/files')
export class StorageController {
  constructor(private readonly storage: StorageService) {}

  @Post()
  @UploadUserRateLimit()
  @ApiOperation({ summary: 'Sube un archivo del usuario autenticado' })
  @ApiConsumes('multipart/form-data')
  @ApiOkResponse({ type: StoredFileDto })
  @UseInterceptors(
    FileInterceptor('file', {
      limits: { fileSize: MAX_FILE_SIZE_BYTES },
      // Los clientes (Dart, navegadores) mandan el nombre en UTF-8 sin
      // `filename*`; multer asume latin1 por defecto y lo corrompería.
      defParamCharset: 'utf8',
    }),
  )
  upload(
    @Req() request: AuthenticatedRequest,
    @UploadedFile() file?: Express.Multer.File,
  ): Promise<StoredFileDto> {
    if (!file) {
      throw new BadRequestException('Archivo requerido');
    }
    return this.storage.save(this.userId(request), file);
  }

  @Get(':id')
  @ApiOperation({
    summary: 'Descarga un archivo del usuario autenticado',
    description:
      'Se sirve siempre como adjunto (`Content-Disposition: attachment`) con `X-Content-Type-Options: nosniff`; los tipos no pasivos salen como `application/octet-stream`.',
  })
  async download(
    @Req() request: AuthenticatedRequest,
    @Param('id') id: string,
    @Res({ passthrough: true }) response: Response,
  ): Promise<StreamableFile> {
    const result = await this.storage.read(this.userId(request), id);
    // Siempre como adjunto y sin sniffing: el mimetype lo declara el cliente
    // (AUD-19, decisión A-14).
    response.set(downloadHeaders(result.metadata));
    return new StreamableFile(result.stream);
  }

  @Delete(':id')
  @HttpCode(204)
  @ApiOperation({ summary: 'Borra un archivo del usuario autenticado' })
  async remove(
    @Req() request: AuthenticatedRequest,
    @Param('id') id: string,
  ): Promise<void> {
    await this.storage.remove(this.userId(request), id);
  }

  private userId(request: AuthenticatedRequest): string {
    const userId = request.user?.sub;
    if (!userId) {
      throw new UnauthorizedException('Token requerido');
    }
    return userId;
  }
}
