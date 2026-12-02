import { trackByUserOrIp } from '../../src/common/rate-limit/rate-limit.module';

describe('trackByUserOrIp (AUD-03)', () => {
  it('usa el id del usuario autenticado cuando existe', () => {
    expect(trackByUserOrIp({ user: { sub: 'user-1' }, ip: '10.0.0.1' })).toBe(
      'user:user-1',
    );
  });

  it('usa la IP cuando la petición aún no está autenticada', () => {
    expect(trackByUserOrIp({ ip: '10.0.0.1' })).toBe('ip:10.0.0.1');
  });

  it('agrupa IPv6 por subred /64 para que rotar la dirección no evada el límite', () => {
    expect(trackByUserOrIp({ ip: '2001:db8:1:2:aaaa::1' })).toBe(
      trackByUserOrIp({ ip: '2001:db8:1:2:bbbb::2' }),
    );
  });
});
