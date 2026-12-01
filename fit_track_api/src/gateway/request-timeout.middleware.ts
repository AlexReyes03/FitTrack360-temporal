import type { NextFunction, Request, Response } from 'express';

export const DEFAULT_REQUEST_TIMEOUT_MS = 30_000;

/**
 * Máximo que acepta `setTimeout` (2^31 - 1 ms ≈ 24.8 días). Con un valor
 * mayor Node lo reemplaza por 1 ms y todas las peticiones darían 408.
 */
export const MAX_REQUEST_TIMEOUT_MS = 2_147_483_647;

/**
 * Convierte `REQUEST_TIMEOUT_MS` en milisegundos. Devuelve `undefined` si viene
 * vacío y `null` si no es un entero positivo dentro del rango de `setTimeout`.
 * Se usa `Number` (no `parseInt`) para que `"30s"` sea inválido en vez de 30 ms.
 */
function parseRequestTimeoutMs(
  raw: string | undefined,
): number | null | undefined {
  const text = raw?.trim() ?? '';
  if (text === '') {
    return undefined;
  }
  const value = Number(text);
  if (
    !Number.isInteger(value) ||
    value <= 0 ||
    value > MAX_REQUEST_TIMEOUT_MS
  ) {
    return null;
  }
  return value;
}

/**
 * Timeout efectivo del middleware. Ante un valor inválido usa el valor por
 * defecto (defensa en profundidad: `validateEnv` ya lo rechaza al arrancar con
 * `assertValidRequestTimeoutMs`).
 */
export function resolveRequestTimeoutMs(
  raw: string | undefined = process.env.REQUEST_TIMEOUT_MS,
): number {
  return parseRequestTimeoutMs(raw) ?? DEFAULT_REQUEST_TIMEOUT_MS;
}

/**
 * Validación al arrancar (la llama `validateEnv`), igual que `PORT` y
 * `RATE_LIMIT_*`: un valor mal escrito falla temprano con un mensaje claro en
 * lugar de cambiar en silencio el comportamiento del API.
 */
export function assertValidRequestTimeoutMs(raw: string | undefined): void {
  if (parseRequestTimeoutMs(raw) === null) {
    throw new Error(
      `REQUEST_TIMEOUT_MS inválido: "${raw?.trim()}". Usa un entero de milisegundos ` +
        `mayor que 0 y hasta ${MAX_REQUEST_TIMEOUT_MS}, sin unidades ` +
        `(por defecto ${DEFAULT_REQUEST_TIMEOUT_MS}).`,
    );
  }
}

/**
 * Responde 408 `REQUEST_TIMEOUT` si la petición no terminó a tiempo.
 *
 * Limitación (AUD-11, decisión A-09 en docs/specs/04-arquitectura.md): el 408
 * NO cancela el handler. Express no ofrece una forma segura de abortar una
 * promesa ya en curso, así que el handler sigue y sus efectos (p. ej. un INSERT
 * de un POST lento) se aplican aunque el cliente ya recibió el 408; si el
 * cliente reintenta, puede duplicar el registro. No se usa una clave de
 * idempotencia por ahora: con el timeout de 30 s y las consultas actuales (de
 * milisegundos) el caso es improbable, y exigirla implicaría cambiar el
 * contrato de todos los POST de creación y la app.
 *
 * Sin doble respuesta: el temporizador no escribe si el handler ya envió
 * cabeceras (`headersSent`) y se cancela con `finish`/`close`. A la inversa, la
 * respuesta tardía del handler falla al escribir sobre un response ya enviado y
 * `HttpExceptionFilter` la descarta porque `headersSent` ya es `true`.
 */
export function createRequestTimeoutMiddleware(
  timeoutMs: number = resolveRequestTimeoutMs(),
) {
  return (req: Request, res: Response, next: NextFunction): void => {
    const timer = setTimeout(() => {
      if (res.headersSent) {
        return;
      }
      const requestId =
        (res.locals.requestId as string | undefined) ??
        (req as Request & { requestId?: string }).requestId ??
        'unknown';
      res.status(408).json({
        code: 'REQUEST_TIMEOUT',
        message: 'La solicitud excedió el tiempo máximo de espera',
        requestId,
      });
    }, timeoutMs);

    const clear = (): void => {
      clearTimeout(timer);
    };
    res.on('finish', clear);
    res.on('close', clear);
    next();
  };
}
