import {
  BadRequestException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  NotFoundException,
  UnauthorizedException,
  type ArgumentsHost,
} from '@nestjs/common';
import {
  HttpExceptionFilter,
  translateDefaultMessage,
} from '../../src/common/filters/http-exception.filter';

type Captured = { status?: number; body?: Record<string, unknown> };

function run(exception: unknown): Captured {
  const captured: Captured = {};
  const response = {
    headersSent: false,
    locals: { requestId: 'req-1' },
    getHeader: () => undefined,
    status(code: number) {
      captured.status = code;
      return this;
    },
    json(body: Record<string, unknown>) {
      captured.body = body;
      return this;
    },
  };
  const host = {
    switchToHttp: () => ({
      getResponse: () => response,
      getRequest: () => ({}),
    }),
  } as unknown as ArgumentsHost;
  new HttpExceptionFilter().catch(exception, host);
  return captured;
}

describe('HttpExceptionFilter: mensajes en español (UX-05 #225)', () => {
  it('conserva los mensajes en español del dominio', () => {
    const out = run(new NotFoundException('Rutina no encontrada'));
    expect(out.status).toBe(404);
    expect(out.body).toMatchObject({
      code: 'NOT_FOUND',
      message: 'Rutina no encontrada',
      requestId: 'req-1',
    });
  });

  it.each([
    [new NotFoundException(), 'Recurso no encontrado'],
    [new NotFoundException('Cannot GET /api/v1/nada'), 'Recurso no encontrado'],
    [new ForbiddenException(), 'No tienes permiso para esta acción'],
    [
      new ForbiddenException('Forbidden resource'),
      'No tienes permiso para esta acción',
    ],
    [new UnauthorizedException(), 'No autorizado'],
    [new BadRequestException(), 'Solicitud inválida'],
    [
      new HttpException(
        'ThrottlerException: Too Many Requests',
        HttpStatus.TOO_MANY_REQUESTS,
      ),
      'Demasiadas solicitudes, espera un momento',
    ],
  ])('traduce el texto por defecto de Nest (%#)', (exception, message) => {
    expect(run(exception).body?.message).toBe(message);
  });

  it('responde 429 con código TOO_MANY_REQUESTS (AUD-03)', () => {
    const out = run(
      new HttpException(
        'ThrottlerException: Too Many Requests',
        HttpStatus.TOO_MANY_REQUESTS,
      ),
    );
    expect(out.status).toBe(429);
    expect(out.body).toEqual({
      code: 'TOO_MANY_REQUESTS',
      message: 'Demasiadas solicitudes, espera un momento',
      requestId: 'req-1',
    });
  });

  it('traduce los errores de whitelist de class-validator', () => {
    const out = run(
      new BadRequestException({
        message: ['property foo should not exist'],
        error: 'Bad Request',
        statusCode: 400,
      }),
    );
    expect(out.body).toMatchObject({
      code: 'VALIDATION_ERROR',
      message: 'El campo foo no está permitido',
    });
  });

  it('usa el mensaje genérico en español para errores no HTTP', () => {
    const out = run(new Error('boom'));
    expect(out.status).toBe(500);
    expect(out.body?.message).toBe('Error interno del servidor');
  });

  it('translateDefaultMessage deja intacto el texto que no reconoce', () => {
    expect(
      translateDefaultMessage('Sesión de entrenamiento no encontrada'),
    ).toBe('Sesión de entrenamiento no encontrada');
    expect(translateDefaultMessage('Internal server error')).toBe(
      'Error interno del servidor',
    );
  });
});
