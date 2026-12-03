import {
  attachmentDisposition,
  downloadContentType,
  downloadHeaders,
  sanitizeFilename,
} from '../../src/storage/download-headers';

describe('download-headers (AUD-19)', () => {
  describe('downloadContentType', () => {
    it.each([
      ['image/jpeg', 'image/jpeg'],
      ['IMAGE/PNG', 'image/png'],
      ['application/pdf', 'application/pdf'],
      ['text/plain; charset=utf-8', 'text/plain'],
    ])('conserva el tipo pasivo %s', (input, expected) => {
      expect(downloadContentType(input)).toBe(expected);
    });

    it.each([
      'text/html',
      'image/svg+xml',
      'application/xhtml+xml',
      'text/xml',
      'application/javascript',
      'text/html; charset=utf-8',
      '',
      undefined,
    ])('degrada %s a application/octet-stream', (input) => {
      expect(downloadContentType(input)).toBe('application/octet-stream');
    });
  });

  describe('sanitizeFilename', () => {
    it('quita rutas, controles y puntos iniciales', () => {
      expect(sanitizeFilename('../../etc/passwd')).toBe('passwd');
      expect(sanitizeFilename('C:\\temp\\nota.txt')).toBe('nota.txt');
      expect(sanitizeFilename('mal\r\nnombre.txt')).toBe('malnombre.txt');
      expect(sanitizeFilename('.env')).toBe('env');
    });

    it('usa un nombre de respaldo si queda vacío', () => {
      expect(sanitizeFilename('')).toBe('archivo');
      expect(sanitizeFilename('/')).toBe('archivo');
      expect(sanitizeFilename(undefined)).toBe('archivo');
    });

    it('acota la longitud', () => {
      expect(sanitizeFilename(`${'a'.repeat(400)}.txt`)).toHaveLength(150);
    });
  });

  describe('attachmentDisposition', () => {
    it('usa solo filename para nombres ASCII', () => {
      expect(attachmentDisposition('reporte.pdf')).toBe(
        'attachment; filename="reporte.pdf"',
      );
    });

    it('agrega filename* UTF-8 (RFC 5987) para nombres no ASCII', () => {
      expect(attachmentDisposition('Progreso año ñ.jpg')).toBe(
        `attachment; filename="Progreso ano n.jpg"; filename*=UTF-8''Progreso%20a%C3%B1o%20%C3%B1.jpg`,
      );
    });

    it('escapa comillas, barras invertidas y caracteres reservados', () => {
      expect(attachmentDisposition(`di"jo's (1)*.txt`)).toBe(
        `attachment; filename="di_jo's (1)*.txt"; filename*=UTF-8''di%22jo%27s%20%281%29%2A.txt`,
      );
    });

    it('no permite inyectar cabeceras', () => {
      const header = attachmentDisposition('x.txt\r\nSet-Cookie: a=b');
      expect(header).not.toMatch(/[\r\n]/);
    });
  });

  it('downloadHeaders arma el conjunto completo', () => {
    expect(
      downloadHeaders({ mimeType: 'text/html', originalName: 'a.html' }),
    ).toEqual({
      'Content-Type': 'application/octet-stream',
      'Content-Disposition': 'attachment; filename="a.html"',
      'X-Content-Type-Options': 'nosniff',
      'Content-Security-Policy': "default-src 'none'; sandbox",
    });
  });
});
