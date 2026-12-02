import { jest } from '@jest/globals';
import { EventEmitter } from 'node:events';
import {
  Controller,
  INestApplication,
  Module,
  Post,
  type NestMiddleware,
} from '@nestjs/common';
import { Test } from '@nestjs/testing';
import type { NextFunction, Request, Response } from 'express';
import request from 'supertest';
import { HttpExceptionFilter } from '../../src/common/filters/http-exception.filter';
import {
  DEFAULT_REQUEST_TIMEOUT_MS,
  MAX_REQUEST_TIMEOUT_MS,
  assertValidRequestTimeoutMs,
  createRequestTimeoutMiddleware,
  resolveRequestTimeoutMs,
} from '../../src/gateway/request-timeout.middleware';

describe('resolveRequestTimeoutMs (AUD-11)', () => {
  it.each([
    ['sin valor', undefined],
    ['vacío', ''],
    ['solo espacios', '   '],
    ['con unidad "30s" (antes se leía como 30 ms)', '30s'],
    ['cero', '0'],
    ['negativo', '-5'],
    ['decimal', '1.5'],
    ['texto', 'abc'],
    ['mayor que el máximo de setTimeout', String(MAX_REQUEST_TIMEOUT_MS + 1)],
  ])('usa el valor por defecto con %s', (_caso, raw) => {
    expect(resolveRequestTimeoutMs(raw)).toBe(DEFAULT_REQUEST_TIMEOUT_MS);
  });

  it('el valor por defecto es 30 000 ms', () => {
    expect(DEFAULT_REQUEST_TIMEOUT_MS).toBe(30_000);
  });

  it.each([
    ['30000', 30_000],
    [' 45000 ', 45_000],
    ['1', 1],
    [String(MAX_REQUEST_TIMEOUT_MS), MAX_REQUEST_TIMEOUT_MS],
  ])('acepta el entero positivo "%s"', (raw, expected) => {
    expect(resolveRequestTimeoutMs(raw)).toBe(expected);
  });

  it('lee REQUEST_TIMEOUT_MS de process.env cuando no recibe argumento', () => {
    const previous = process.env.REQUEST_TIMEOUT_MS;
    try {
      process.env.REQUEST_TIMEOUT_MS = '30s';
      expect(resolveRequestTimeoutMs()).toBe(DEFAULT_REQUEST_TIMEOUT_MS);
      process.env.REQUEST_TIMEOUT_MS = '1200';
      expect(resolveRequestTimeoutMs()).toBe(1200);
    } finally {
      if (previous === undefined) delete process.env.REQUEST_TIMEOUT_MS;
      else process.env.REQUEST_TIMEOUT_MS = previous;
    }
  });
});

describe('assertValidRequestTimeoutMs (AUD-11, validación al arrancar)', () => {
  it.each([undefined, '', '  ', '30000', ' 45000 '])('acepta %p', (raw) => {
    expect(() => assertValidRequestTimeoutMs(raw)).not.toThrow();
  });

  it.each(['30s', '0', '-5', '1.5', 'abc', String(MAX_REQUEST_TIMEOUT_MS + 1)])(
    'rechaza "%s" con un mensaje claro',
    (raw) => {
      expect(() => assertValidRequestTimeoutMs(raw)).toThrow(
        `REQUEST_TIMEOUT_MS inválido: "${raw}"`,
      );
      expect(() => assertValidRequestTimeoutMs(raw)).toThrow(
        /entero de milisegundos/,
      );
    },
  );
});

type FakeResponse = EventEmitter & {
  headersSent: boolean;
  locals: Record<string, unknown>;
  statusCode: number;
  body: unknown;
  writes: number;
  status: ReturnType<typeof jest.fn>;
  json: ReturnType<typeof jest.fn>;
};

function fakeResponse(requestId?: string): FakeResponse {
  const res = new EventEmitter() as FakeResponse;
  res.headersSent = false;
  res.locals = requestId ? { requestId } : {};
  res.statusCode = 200;
  res.body = undefined;
  res.writes = 0;
  res.status = jest.fn((code: number) => {
    res.statusCode = code;
    return res;
  });
  res.json = jest.fn((body: unknown) => {
    // Igual que Express: escribir después de enviar las cabeceras falla.
    if (res.headersSent) {
      throw new Error('ERR_HTTP_HEADERS_SENT');
    }
    res.body = body;
    res.writes += 1;
    res.headersSent = true;
    return res;
  });
  return res;
}

describe('createRequestTimeoutMiddleware (AUD-11, timers falsos)', () => {
  const TIMEOUT_MS = 1000;
  let next: ReturnType<typeof jest.fn>;

  beforeEach(() => {
    jest.useFakeTimers();
    next = jest.fn();
  });

  afterEach(() => {
    jest.clearAllTimers();
    jest.useRealTimers();
  });

  const run = (res: FakeResponse): void => {
    createRequestTimeoutMiddleware(TIMEOUT_MS)(
      {} as Request,
      res as unknown as Response,
      next as NextFunction,
    );
  };

  it('pasa la petición al siguiente handler de inmediato', () => {
    const res = fakeResponse();
    run(res);
    expect(next).toHaveBeenCalledTimes(1);
    expect(res.status).not.toHaveBeenCalled();
  });

  it('responde 408 REQUEST_TIMEOUT con el requestId al superar el tiempo, no antes', () => {
    const res = fakeResponse('req-123');
    run(res);

    jest.advanceTimersByTime(TIMEOUT_MS - 1);
    expect(res.status).not.toHaveBeenCalled();

    jest.advanceTimersByTime(1);
    expect(res.status).toHaveBeenCalledWith(408);
    expect(res.body).toEqual({
      code: 'REQUEST_TIMEOUT',
      message: 'La solicitud excedió el tiempo máximo de espera',
      requestId: 'req-123',
    });
    expect(res.writes).toBe(1);
  });

  it('no responde 408 si el handler ya envió cabeceras (headersSent)', () => {
    const res = fakeResponse();
    run(res);
    res.headersSent = true; // respuesta en curso (p. ej. streaming)

    jest.advanceTimersByTime(TIMEOUT_MS);
    expect(res.status).not.toHaveBeenCalled();
    expect(res.json).not.toHaveBeenCalled();
  });

  it.each(['finish', 'close'])(
    'cancela el temporizador cuando la respuesta emite "%s"',
    (event) => {
      const res = fakeResponse();
      run(res);
      expect(jest.getTimerCount()).toBe(1);

      res.emit(event);
      expect(jest.getTimerCount()).toBe(0);
      jest.advanceTimersByTime(TIMEOUT_MS * 2);
      expect(res.status).not.toHaveBeenCalled();
    },
  );

  it('tras el 408 el temporizador no vuelve a disparar ni escribe otra vez', () => {
    const res = fakeResponse();
    run(res);
    jest.advanceTimersByTime(TIMEOUT_MS);
    res.emit('finish');

    jest.advanceTimersByTime(TIMEOUT_MS * 5);
    expect(res.status).toHaveBeenCalledTimes(1);
    expect(res.writes).toBe(1);
  });
});

/**
 * Pila real (Nest + Express + HttpExceptionFilter) con temporizadores reales y
 * cortos: el handler no se cancela al dar 408 (limitación documentada en A-09)
 * y su respuesta tardía no produce una segunda respuesta.
 */
describe('timeout con la pila real de Nest (AUD-11)', () => {
  const sideEffects: string[] = [];
  const writeHeadCalls: number[] = [];
  let handlerDone: Promise<void>;
  let markHandlerDone: () => void;

  @Controller('lento')
  class SlowController {
    @Post()
    async create(): Promise<{ ok: true }> {
      await new Promise((resolve) => setTimeout(resolve, 150));
      sideEffects.push('guardado');
      markHandlerDone();
      return { ok: true };
    }
  }

  @Module({ controllers: [SlowController] })
  class SlowModule {}

  /** Cuenta cuántas veces se intenta escribir el status/cabeceras. */
  class CountWritesMiddleware implements NestMiddleware {
    use(_req: Request, res: Response, next: NextFunction): void {
      const original = res.writeHead.bind(res) as (
        ...args: unknown[]
      ) => Response;
      const counted = (...args: unknown[]): Response => {
        writeHeadCalls.push(res.statusCode);
        return original(...args);
      };
      (res as unknown as { writeHead: typeof counted }).writeHead = counted;
      next();
    }
  }

  let app: INestApplication;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [SlowModule],
    }).compile();
    app = moduleRef.createNestApplication({ logger: false });
    const counter = new CountWritesMiddleware();
    app.use(counter.use.bind(counter));
    app.use(createRequestTimeoutMiddleware(40));
    app.useGlobalFilters(new HttpExceptionFilter());
    await app.init();
  });

  afterAll(async () => {
    await app.close();
  });

  it('responde 408 una sola vez aunque el handler termine (y guarde) después', async () => {
    handlerDone = new Promise((resolve) => {
      markHandlerDone = resolve;
    });

    const res = await request(app.getHttpServer()).post('/lento').expect(408);
    expect(res.body.code).toBe('REQUEST_TIMEOUT');
    expect(sideEffects).toEqual([]);

    await handlerDone;
    // Deja que Nest intente escribir la respuesta tardía.
    await new Promise((resolve) => setTimeout(resolve, 50));

    // El handler NO se cancela: el efecto secundario ocurre igual.
    expect(sideEffects).toEqual(['guardado']);
    // Pero solo hubo una respuesta (408); la tardía se descarta por headersSent.
    expect(writeHeadCalls).toEqual([408]);
  });
});
