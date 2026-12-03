/**
 * Cabeceras de descarga del almacenamiento genérico (AUD-19, decisión A-14).
 *
 * El `mimetype` lo declara el cliente al subir, así que no se confía en él para
 * mostrar el archivo: siempre se sirve como adjunto, con `nosniff` y una CSP
 * que bloquea scripts aunque un navegador intentara abrirlo. Los tipos que un
 * navegador podría ejecutar (HTML, SVG, XML, JS...) salen además como
 * `application/octet-stream`.
 */

/** Tipos pasivos que se conservan en `Content-Type` al descargar. */
const PASSIVE_MIME_TYPES = new Set([
  'image/jpeg',
  'image/png',
  'image/webp',
  'image/gif',
  'image/heic',
  'image/heif',
  'application/pdf',
  'text/plain',
  'text/csv',
]);

const FALLBACK_MIME_TYPE = 'application/octet-stream';
const FALLBACK_FILENAME = 'archivo';
const MAX_FILENAME_LENGTH = 150;

/** Política para el propio documento descargado: nada se carga ni se ejecuta. */
export const DOWNLOAD_CONTENT_SECURITY_POLICY = "default-src 'none'; sandbox";

/**
 * Devuelve el `Content-Type` con el que se sirve un archivo: el declarado si es
 * un tipo pasivo conocido, o `application/octet-stream` en cualquier otro caso.
 */
export function downloadContentType(mimeType: string | undefined): string {
  const normalized = (mimeType ?? '').split(';')[0]!.trim().toLowerCase();
  return PASSIVE_MIME_TYPES.has(normalized) ? normalized : FALLBACK_MIME_TYPE;
}

/**
 * Nombre de archivo limpio: sin rutas, sin caracteres de control y con un
 * largo acotado. Conserva caracteres no ASCII (van en `filename*`).
 */
export function sanitizeFilename(originalName: string | undefined): string {
  const base = (originalName ?? '').split(/[\\/]/).pop() ?? '';
  const cleaned = Array.from(base)
    .filter((char) => {
      const code = char.codePointAt(0)!;
      return code >= 0x20 && code !== 0x7f && !(code >= 0x80 && code < 0xa0);
    })
    .join('')
    .trim()
    .replace(/^\.+/, '');
  const limited = Array.from(cleaned).slice(0, MAX_FILENAME_LENGTH).join('');
  return limited.length > 0 ? limited : FALLBACK_FILENAME;
}

/** Versión ASCII para el parámetro `filename` (RFC 6266 §4.3). */
function asciiFallback(filename: string): string {
  const ascii = filename
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^\x20-\x7e]/g, '_')
    .replace(/["\\%]/g, '_');
  return ascii.trim().length > 0 ? ascii : FALLBACK_FILENAME;
}

/** Codificación `ext-value` de RFC 5987 (UTF-8 con escapes `%XX`). */
function encodeRfc5987(value: string): string {
  return encodeURIComponent(value).replace(
    /['()*]/g,
    (char) => `%${char.charCodeAt(0).toString(16).toUpperCase()}`,
  );
}

/**
 * `Content-Disposition: attachment` con `filename` ASCII de respaldo y
 * `filename*` UTF-8 para nombres no ASCII (RFC 6266 y RFC 5987).
 */
export function attachmentDisposition(
  originalName: string | undefined,
): string {
  const filename = sanitizeFilename(originalName);
  const fallback = asciiFallback(filename);
  const header = `attachment; filename="${fallback}"`;
  return fallback === filename
    ? header
    : `${header}; filename*=UTF-8''${encodeRfc5987(filename)}`;
}

/** Todas las cabeceras de una descarga del almacenamiento genérico. */
export function downloadHeaders(metadata: {
  mimeType: string;
  originalName: string;
}): Record<string, string> {
  return {
    'Content-Type': downloadContentType(metadata.mimeType),
    'Content-Disposition': attachmentDisposition(metadata.originalName),
    'X-Content-Type-Options': 'nosniff',
    'Content-Security-Policy': DOWNLOAD_CONTENT_SECURITY_POLICY,
  };
}
