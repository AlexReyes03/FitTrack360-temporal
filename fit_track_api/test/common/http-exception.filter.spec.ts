import { jest } from '@jest/globals';
import {
  BadRequestException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Logger,
  NotFoundException,
  UnauthorizedException,
  type ArgumentsHost,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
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

/** Error real del cliente de Prisma, como lo lanza una consulta fallida. */
function prismaError(
  code: string,
  meta?: Record<string, unknown>,
): Prisma.PrismaClientKnownRequestError {
  return new Prisma.PrismaClientKnownRequestError(
    `Invalid \`prisma.routine.delete()\` invocation: tabla "Routine" (${code})`,
    { code, clientVersion: '6.19.3', meta },
  );
}

describe('HttpExceptionFilter: errores conocidos de Prisma (AUD-12 #272)', () => {
  let logError: jest.SpiedFunction<Logger['error']>;

  beforeEach(() => {
    logError = jest
      .spyOn(Logger.prototype, 'error')
      .mockImplementation(() => undefined);
  });

  afterEach(() => {
    logError.mockRestore();
  });

  it('P2025 (registro no encontrado) responde 404 NOT_FOUND', () => {
    const out = run(
      prismaError('P2025', { modelName: 'Routine', cause: 'Record not found' }),
    );
    expect(out.status).toBe(404);
    expect(out.body).toEqual({
      code: 'NOT_FOUND',
      message: 'Recurso no encontrado',
      requestId: 'req-1',
    });
    expect(logError).not.toHaveBeenCalled();
  });

  it('P2002 (valor único duplicado) responde 409 CONFLICT sin nombrar columnas', () => {
    const out = run(
      prismaError('P2002', { modelName: 'User', target: ['username'] }),
    );
    expect(out.status).toBe(409);
    expect(out.body).toEqual({
      code: 'CONFLICT',
      message: 'Ya existe un registro con esos datos',
      requestId: 'req-1',
    });
    expect(JSON.stringify(out.body)).not.toMatch(/username|User|P2002/);
    expect(logError).not.toHaveBeenCalled();
  });

  it('P2003 (llave foránea) responde 409 CONFLICT sin nombrar la relación', () => {
    const out = run(
      prismaError('P2003', { field_name: 'RoutineExercise_exerciseId_fkey' }),
    );
    expect(out.status).toBe(409);
    expect(out.body).toEqual({
      code: 'CONFLICT',
      message: 'La operación entra en conflicto con datos relacionados',
      requestId: 'req-1',
    });
    expect(logError).not.toHaveBeenCalled();
  });

  it('otro código de Prisma (P2010) sigue en 500 sin detalles internos y se registra', () => {
    const out = run(
      prismaError('P2010', { code: '42P01', message: 'Routine' }),
    );
    expect(out.status).toBe(500);
    expect(out.body).toEqual({
      code: 'INTERNAL_ERROR',
      message: 'Error interno del servidor',
      requestId: 'req-1',
    });
    expect(JSON.stringify(out.body)).not.toMatch(/P2010|Routine|prisma/i);
    expect(logError).toHaveBeenCalledTimes(1);
    expect(String(logError.mock.calls[0][0])).toContain('req-1');
  });

  it('reconoce el error por nombre y código aunque venga de otra instancia del cliente', () => {
    const foreign = Object.assign(new Error('No record was found'), {
      name: 'PrismaClientKnownRequestError',
      code: 'P2025',
      clientVersion: '6.19.3',
    });
    expect(foreign instanceof Prisma.PrismaClientKnownRequestError).toBe(false);
    expect(run(foreign).status).toBe(404);
  });

  it('no confunde un error cualquiera con propiedad code con uno de Prisma', () => {
    const out = run(Object.assign(new Error('ENOENT'), { code: 'P2025' }));
    expect(out.status).toBe(500);
    expect(logError).toHaveBeenCalledTimes(1);
  });

  it('las HttpException 4xx no se registran como error del servidor', () => {
    run(new NotFoundException('Rutina no encontrada'));
    expect(logError).not.toHaveBeenCalled();
  });
});
