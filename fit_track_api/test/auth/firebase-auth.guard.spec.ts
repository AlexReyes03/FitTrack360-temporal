import {
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import type { ExecutionContext } from '@nestjs/common';
import { jest } from '@jest/globals';
import { FirebaseAuthGuard } from '../../src/auth/firebase-auth.guard';
import type { FirebaseTokenVerifier } from '../../src/auth/firebase-token.verifier';
import type { PrismaService } from '../../src/prisma/prisma.service';

function createContext(authorization?: string): ExecutionContext {
  const request: { headers: { authorization?: string }; user?: unknown } = {
    headers: { authorization },
  };
  return {
    switchToHttp: () => ({
      getRequest: () => request,
    }),
  } as ExecutionContext;
}

function userOf(context: ExecutionContext): unknown {
  return context.switchToHttp().getRequest<{ user?: unknown }>().user;
}

describe('FirebaseAuthGuard', () => {
  const prisma = {
    user: {
      findUnique: async () => null,
    },
  } as unknown as PrismaService;

  it('repropaga ServiceUnavailableException (503) sin convertirlo en 401', async () => {
    const verifier: FirebaseTokenVerifier = {
      verifyIdToken: async () => {
        throw new ServiceUnavailableException('Firebase Admin no configurado');
      },
    };
    const guard = new FirebaseAuthGuard(verifier, prisma);

    await expect(
      guard.canActivate(createContext('Bearer cualquier-token')),
    ).rejects.toBeInstanceOf(ServiceUnavailableException);
  });

  it('mapea fallos de token a UnauthorizedException', async () => {
    const verifier: FirebaseTokenVerifier = {
      verifyIdToken: async () => {
        throw new Error('firma invalida');
      },
    };
    const guard = new FirebaseAuthGuard(verifier, prisma);

    await expect(
      guard.canActivate(createContext('Bearer token-malo')),
    ).rejects.toBeInstanceOf(UnauthorizedException);
  });
  describe('AUD-16: rechaza con 401 sin tocar la base ni Firebase', () => {
    it.each([
      ['sin header', undefined],
      ['header vacío', ''],
      ['esquema Basic', 'Basic dXNlcjpwYXNz'],
      ['Bearer sin token', 'Bearer'],
      ['Bearer con token vacío', 'Bearer '],
      ['esquema en minúsculas', 'bearer mock:firebase1:u@example.test'],
    ])('%s', async (_caso, authorization) => {
      const verifyIdToken = jest.fn<FirebaseTokenVerifier['verifyIdToken']>();
      const findUnique = jest.fn(async () => null);
      const guard = new FirebaseAuthGuard({ verifyIdToken }, {
        user: { findUnique },
      } as unknown as PrismaService);
      const context = createContext(authorization);

      await expect(guard.canActivate(context)).rejects.toBeInstanceOf(
        UnauthorizedException,
      );
      expect(verifyIdToken).not.toHaveBeenCalled();
      expect(findUnique).not.toHaveBeenCalled();
      expect(userOf(context)).toBeUndefined();
    });
  });

  it('AUD-16: token válido de un usuario inexistente responde 401', async () => {
    const verifyIdToken = jest.fn<FirebaseTokenVerifier['verifyIdToken']>(
      async () => ({ uid: 'firebase-sin-perfil', email: 'nadie@example.test' }),
    );
    const findUnique = jest.fn(async () => null);
    const guard = new FirebaseAuthGuard({ verifyIdToken }, {
      user: { findUnique },
    } as unknown as PrismaService);
    const context = createContext('Bearer token-valido');

    await expect(guard.canActivate(context)).rejects.toThrow(
      new UnauthorizedException('Usuario no sincronizado'),
    );
    expect(verifyIdToken).toHaveBeenCalledWith('token-valido');
    expect(findUnique).toHaveBeenCalledWith({
      where: { firebaseUid: 'firebase-sin-perfil' },
    });
    expect(userOf(context)).toBeUndefined();
  });

  it('con usuario existente adjunta sub, email y firebaseUid', async () => {
    const guard = new FirebaseAuthGuard(
      {
        verifyIdToken: async () => ({
          uid: 'firebase1',
          email: 'token@example.test',
        }),
      },
      {
        user: {
          findUnique: async () => ({ id: 'u1', email: 'u@example.test' }),
        },
      } as unknown as PrismaService,
    );
    const context = createContext('Bearer token-valido');

    await expect(guard.canActivate(context)).resolves.toBe(true);
    expect(userOf(context)).toEqual({
      sub: 'u1',
      email: 'u@example.test',
      firebaseUid: 'firebase1',
    });
  });
});
