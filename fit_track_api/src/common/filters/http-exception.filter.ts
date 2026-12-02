import {
  ArgumentsHost,
  Catch,
  ExceptionFilter,
  HttpException,
  HttpStatus,
  Logger,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import type { Request, Response } from 'express';
import {
  REQUEST_ID_HEADER,
  type RequestWithId,
} from '../../gateway/request-id.middleware';

export type ApiErrorBody = {
  code: string;
  message: string;
  requestId: string;
};

export function mapStatusToCode(
  status: number,
  isValidationError: boolean,
): string {
  if (status === HttpStatus.BAD_REQUEST) {
    return isValidationError ? 'VALIDATION_ERROR' : 'BAD_REQUEST';
  }
  switch (status) {
    case HttpStatus.UNAUTHORIZED:
      return 'UNAUTHORIZED';
    case HttpStatus.FORBIDDEN:
      return 'FORBIDDEN';
    case HttpStatus.NOT_FOUND:
      return 'NOT_FOUND';
    case HttpStatus.REQUEST_TIMEOUT:
      return 'REQUEST_TIMEOUT';
    case HttpStatus.PAYLOAD_TOO_LARGE:
      return 'PAYLOAD_TOO_LARGE';
    case HttpStatus.TOO_MANY_REQUESTS:
      return 'TOO_MANY_REQUESTS';
    default:
      return status >= 500 ? 'INTERNAL_ERROR' : 'BAD_REQUEST';
  }
}

/**
 * Textos por defecto de Nest/Express/class-validator en inglés y su versión
 * en español. Los mensajes del dominio ya están en español y no cambian.
 */
const DEFAULT_MESSAGES: ReadonlyMap<string, string> = new Map([
  ['bad request', 'Solicitud inválida'],
  ['unauthorized', 'No autorizado'],
  ['forbidden', 'No tienes permiso para esta acción'],
  ['forbidden resource', 'No tienes permiso para esta acción'],
  ['not found', 'Recurso no encontrado'],
  ['conflict', 'Conflicto con datos existentes'],
  ['request timeout', 'La solicitud excedió el tiempo máximo de espera'],
  ['payload too large', 'El cuerpo de la petición supera el límite permitido'],
  ['unsupported media type', 'Tipo de archivo no compatible'],
  ['unprocessable entity', 'Solicitud inválida'],
  ['too many requests', 'Demasiadas solicitudes, espera un momento'],
  [
    'throttlerexception: too many requests',
    'Demasiadas solicitudes, espera un momento',
  ],
  ['internal server error', 'Error interno del servidor'],
  ['service unavailable', 'Servicio no disponible temporalmente'],
]);

const CANNOT_ROUTE = /^Cannot (GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS) /;
const NOT_WHITELISTED = /^property (\S+) should not exist$/;

/** Traduce un texto por defecto en inglés; devuelve igual el que no conoce. */
export function translateDefaultMessage(message: string): string {
  const known = DEFAULT_MESSAGES.get(message.trim().toLowerCase());
  if (known) return known;
  if (CANNOT_ROUTE.test(message)) return 'Recurso no encontrado';
  const field = NOT_WHITELISTED.exec(message);
  if (field) return `El campo ${field[1]} no está permitido`;
  return message;
}

function isValidationPayload(payload: unknown): boolean {
  if (typeof payload !== 'object' || payload === null) {
    return false;
  }
  const record = payload as Record<string, unknown>;
  if (Array.isArray(record.message)) {
    return true;
  }
  return record.error === 'Bad Request' && typeof record.message === 'string';
}

function extractMessage(payload: unknown, fallback: string): string {
  if (typeof payload === 'string' && payload.trim() !== '') {
    return translateDefaultMessage(payload);
  }
  if (typeof payload === 'object' && payload !== null) {
    const record = payload as Record<string, unknown>;
    if (Array.isArray(record.message)) {
      return record.message
        .map((item) => translateDefaultMessage(String(item)))
        .join(' ');
    }
    if (typeof record.message === 'string' && record.message.trim() !== '') {
      return translateDefaultMessage(record.message);
    }
  }
  return translateDefaultMessage(fallback);
}

function resolveRequestId(req: Request, res: Response): string {
  const fromLocals = res.locals.requestId;
  if (typeof fromLocals === 'string' && fromLocals.length > 0) {
    return fromLocals;
  }
  const fromReq = (req as RequestWithId).requestId;
  if (typeof fromReq === 'string' && fromReq.length > 0) {
    return fromReq;
  }
  const header = res.getHeader(REQUEST_ID_HEADER);
  if (typeof header === 'string' && header.length > 0) {
    return header;
  }
  return 'unknown';
}

function isPayloadTooLarge(exception: unknown): boolean {
  if (typeof exception !== 'object' || exception === null) {
    return false;
  }
  const err = exception as {
    type?: string;
    status?: number;
    statusCode?: number;
  };
  return (
    err.type === 'entity.too.large' ||
    err.status === 413 ||
    err.statusCode === 413
  );
}

type MappedPrismaError = {
  status: HttpStatus;
  code: string;
  message: string;
};

/**
 * Errores conocidos de Prisma que describen un estado del cliente y no una
 * falla del servidor (AUD-12). Los mensajes son genéricos: nunca incluyen
 * tablas, columnas ni el `meta` de Prisma. Cualquier otro código sigue en 500.
 * - P2025: el registro ya no existe (p. ej. dos borrados simultáneos).
 * - P2002: choca con un valor único existente.
 * - P2003: choca con una llave foránea (registro en uso o padre ya borrado);
 *   los servicios validan ids y dueño antes de escribir, así que llegar aquí
 *   es una carrera con otra petición, no un bug.
 */
const PRISMA_KNOWN_ERRORS: ReadonlyMap<string, MappedPrismaError> = new Map([
  [
    'P2025',
    {
      status: HttpStatus.NOT_FOUND,
      code: 'NOT_FOUND',
      message: 'Recurso no encontrado',
    },
  ],
  [
    'P2002',
    {
      status: HttpStatus.CONFLICT,
      code: 'CONFLICT',
      message: 'Ya existe un registro con esos datos',
    },
  ],
  [
    'P2003',
    {
      status: HttpStatus.CONFLICT,
      code: 'CONFLICT',
      message: 'La operación entra en conflicto con datos relacionados',
    },
  ],
]);

/**
 * `instanceof` falla si el error viene de otra copia del cliente (p. ej. en
 * Jest ESM), así que también se reconoce por nombre y código `P####`.
 */
function prismaKnownErrorCode(exception: unknown): string | undefined {
  if (exception instanceof Prisma.PrismaClientKnownRequestError) {
    return exception.code;
  }
  if (typeof exception !== 'object' || exception === null) {
    return undefined;
  }
  const err = exception as { name?: unknown; code?: unknown };
  if (
    err.name === 'PrismaClientKnownRequestError' &&
    typeof err.code === 'string' &&
    /^P\d{4}$/.test(err.code)
  ) {
    return err.code;
  }
  return undefined;
}

export function mapPrismaKnownError(
  exception: unknown,
): MappedPrismaError | undefined {
  const code = prismaKnownErrorCode(exception);
  return code === undefined ? undefined : PRISMA_KNOWN_ERRORS.get(code);
}

@Catch()
export class HttpExceptionFilter implements ExceptionFilter {
  private readonly logger = new Logger(HttpExceptionFilter.name);

  catch(exception: unknown, host: ArgumentsHost): void {
    const ctx = host.switchToHttp();
    const response = ctx.getResponse<Response>();
    const request = ctx.getRequest<Request>();

    if (response.headersSent) {
      return;
    }

    let status = HttpStatus.INTERNAL_SERVER_ERROR;
    let message = 'Error interno del servidor';
    let validation = false;
    let customCode: string | undefined;
    const prismaMapped = mapPrismaKnownError(exception);

    if (isPayloadTooLarge(exception)) {
      status = HttpStatus.PAYLOAD_TOO_LARGE;
      message = 'El cuerpo de la petición supera el límite permitido';
    } else if (exception instanceof HttpException) {
      status = exception.getStatus();
      const payload = exception.getResponse();
      validation =
        status === HttpStatus.BAD_REQUEST && isValidationPayload(payload);
      message = extractMessage(payload, exception.message);
      if (typeof payload === 'object' && payload !== null) {
        const payloadCode = (payload as { code?: unknown }).code;
        if (typeof payloadCode === 'string' && payloadCode.trim() !== '') {
          customCode = payloadCode;
        }
      }
      if (status >= 500 && process.env.NODE_ENV === 'production') {
        message = 'Error interno del servidor';
      }
    } else if (prismaMapped) {
      status = prismaMapped.status;
      message = prismaMapped.message;
      customCode = prismaMapped.code;
    }

    const requestId = resolveRequestId(request, response);
    if (status === HttpStatus.INTERNAL_SERVER_ERROR) {
      this.logUnexpected(exception, requestId);
    }
    const body: ApiErrorBody = {
      code: customCode ?? mapStatusToCode(status, validation),
      message,
      requestId,
    };

    response.status(status).json(body);
  }

  /**
   * Solo errores no controlados: los detalles internos van al log del
   * servidor (con el requestId para correlacionar) y nunca a la respuesta.
   */
  private logUnexpected(exception: unknown, requestId: string): void {
    if (exception instanceof HttpException) return;
    const detail =
      exception instanceof Error
        ? (exception.stack ?? exception.message)
        : String(exception);
    this.logger.error(`[${requestId}] Error no controlado`, detail);
  }
}
