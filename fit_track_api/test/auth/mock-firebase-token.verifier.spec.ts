import {
  MOCK_UNVERIFIED_FLAG,
  MockFirebaseTokenVerifier,
} from '../../src/auth/firebase-token.verifier';

describe('MockFirebaseTokenVerifier', () => {
  const verifier = new MockFirebaseTokenVerifier();

  it('acepta mock:<uid>:<email> con el correo verificado por defecto', async () => {
    await expect(
      verifier.verifyIdToken('mock:uid-ana:ana@test.com'),
    ).resolves.toEqual({
      uid: 'uid-ana',
      email: 'ana@test.com',
      emailVerified: true,
    });
  });

  it('acepta el proveedor opcional y lo sigue tratando como verificado', async () => {
    await expect(
      verifier.verifyIdToken('mock:uid-ana:ana@test.com:google.com'),
    ).resolves.toMatchObject({ emailVerified: true });
  });

  it('AUD-02: el segmento unverified simula un correo sin verificar', async () => {
    await expect(
      verifier.verifyIdToken(
        `mock:uid-ana:ana@test.com:${MOCK_UNVERIFIED_FLAG}`,
      ),
    ).resolves.toEqual({
      uid: 'uid-ana',
      email: 'ana@test.com',
      emailVerified: false,
    });
    await expect(
      verifier.verifyIdToken(
        `mock:uid-ana:ana@test.com:password:${MOCK_UNVERIFIED_FLAG}`,
      ),
    ).resolves.toMatchObject({ emailVerified: false });
  });

  it('rechaza tokens sin el prefijo o sin correo', async () => {
    await expect(verifier.verifyIdToken('uid:ana@test.com')).rejects.toThrow();
    await expect(verifier.verifyIdToken('mock:uid-ana:')).rejects.toThrow();
  });
});
