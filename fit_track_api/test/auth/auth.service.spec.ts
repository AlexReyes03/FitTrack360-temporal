import {
  ConflictException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../src/prisma/prisma.service';
import {
  AuthService,
  EMAIL_NOT_VERIFIED_CODE,
} from '../../src/auth/auth.service';
import { RegisterDto } from '../../src/auth/dto/register.dto';
import {
  FIREBASE_TOKEN_VERIFIER,
  MockFirebaseTokenVerifier,
  type FirebaseTokenVerifier,
} from '../../src/auth/firebase-token.verifier';
import { NotificationEventsService } from '../../src/notifications/notification-events.service';

const anaRegistration: RegisterDto = {
  username: 'ana',
  displayName: 'Ana',
  privacyConsent: true,
  privacyNoticeVersion: '1',
};

const ANA_TOKEN = 'mock:firebase-ana:ana@test.com';
const BETO_TOKEN = 'mock:firebase-beto:beto@test.com';
/** Cuenta email/contraseña creada con el correo de Ana sin verificarlo. */
const ATTACKER_TOKEN = 'mock:firebase-atacante:ana@test.com:unverified';

/** Respuesta que el filtro global serializa para un 401 de AUD-02. */
async function expectEmailNotVerified(promise: Promise<unknown>) {
  const error: unknown = await promise.then(
    () => null,
    (caught: unknown) => caught,
  );
  expect(error).toBeInstanceOf(UnauthorizedException);
  expect((error as UnauthorizedException).getResponse()).toEqual({
    code: EMAIL_NOT_VERIFIED_CODE,
    message: 'Verifica tu correo electrónico para continuar.',
  });
}

interface StoredAccount {
  id: string;
  firebaseUid: string | null;
  email: string;
  username: string;
  displayName: string;
  privacyConsentAt: Date;
  privacyNoticeVersion: string;
}

function createInMemoryStore() {
  const accounts: StoredAccount[] = [];

  return {
    accounts,
    user: {
      findUnique: ({
        where,
      }: {
        where: {
          email?: string;
          username?: string;
          firebaseUid?: string;
        };
      }) =>
        Promise.resolve(
          accounts.find(
            (account) =>
              (where.email !== undefined && account.email === where.email) ||
              (where.username !== undefined &&
                account.username === where.username) ||
              (where.firebaseUid !== undefined &&
                account.firebaseUid === where.firebaseUid),
          ) ?? null,
        ),
      create: ({ data }: { data: Omit<StoredAccount, 'id'> }) => {
        const account = { id: `user-${accounts.length + 1}`, ...data };
        accounts.push(account);
        return Promise.resolve(account);
      },
    },
    /** Sustituye create para simular carrera de unicidad Prisma. */
    failCreateWithP2002() {
      this.user.create = () =>
        Promise.reject(
          new Prisma.PrismaClientKnownRequestError('Unique constraint failed', {
            code: 'P2002',
            clientVersion: 'test',
            meta: { target: ['email'] },
          }),
        );
    },
  };
}

describe('AuthService (Firebase Auth)', () => {
  let service: AuthService;
  let store: ReturnType<typeof createInMemoryStore>;

  beforeEach(async () => {
    store = createInMemoryStore();

    const moduleRef = await Test.createTestingModule({
      providers: [
        AuthService,
        { provide: PrismaService, useValue: store },
        {
          provide: FIREBASE_TOKEN_VERIFIER,
          useValue: new MockFirebaseTokenVerifier(),
        },
      ],
    }).compile();

    service = moduleRef.get(AuthService);
  });

  describe('registro sincronizado', () => {
    it('rechaza con conflicto un correo que ya pertenece a otra cuenta', async () => {
      await service.register(ANA_TOKEN, anaRegistration);

      await expect(
        service.register(ANA_TOKEN, {
          ...anaRegistration,
          username: 'otra',
        }),
      ).rejects.toBeInstanceOf(ConflictException);
      expect(store.accounts).toHaveLength(1);
    });

    it('rechaza con conflicto un usuario que ya pertenece a otra cuenta', async () => {
      await service.register(ANA_TOKEN, anaRegistration);

      await expect(
        service.register(BETO_TOKEN, anaRegistration),
      ).rejects.toBeInstanceOf(ConflictException);
      expect(store.accounts).toHaveLength(1);
    });

    it('guarda firebaseUid, consentimiento y no emite JWT propios', async () => {
      const profile = await service.register(ANA_TOKEN, anaRegistration);

      const [account] = store.accounts;
      expect(account.firebaseUid).toBe('firebase-ana');
      expect(account.email).toBe('ana@test.com');
      expect(account.privacyConsentAt).toBeInstanceOf(Date);
      expect(account.privacyNoticeVersion).toBe(
        anaRegistration.privacyNoticeVersion,
      );
      expect(profile).toMatchObject({
        id: account.id,
        firebaseUid: 'firebase-ana',
        email: 'ana@test.com',
        username: 'ana',
      });
      expect(profile).not.toHaveProperty('accessToken');
      expect(profile).not.toHaveProperty('passwordHash');
    });

    it('rechaza un Bearer invalido', async () => {
      await expect(
        service.register('no-es-mock', anaRegistration),
      ).rejects.toBeInstanceOf(UnauthorizedException);
    });

    it('mapea P2002 de create a ConflictException (409)', async () => {
      store.failCreateWithP2002();

      await expect(
        service.register(ANA_TOKEN, anaRegistration),
      ).rejects.toBeInstanceOf(ConflictException);
      expect(store.accounts).toHaveLength(0);
    });
  });

  describe('session', () => {
    beforeEach(async () => {
      await service.register(ANA_TOKEN, anaRegistration);
    });

    it('resuelve el User existente por firebaseUid', async () => {
      const profile = await service.session(ANA_TOKEN);
      expect(profile.username).toBe('ana');
      expect(profile.firebaseUid).toBe('firebase-ana');
    });

    it('rechaza si Firebase existe pero no hay User en Postgres', async () => {
      await expect(service.session(BETO_TOKEN)).rejects.toBeInstanceOf(
        UnauthorizedException,
      );
    });

    it('rechaza un Bearer invalido con 401', async () => {
      await expect(service.session('token-basura')).rejects.toBeInstanceOf(
        UnauthorizedException,
      );
    });

    it('AUTH-02: mismo correo con otro firebaseUid no duplica User', async () => {
      const googleSameEmail = 'mock:google-ana:ana@test.com:google.com';
      await expect(service.session(googleSameEmail)).rejects.toBeInstanceOf(
        ConflictException,
      );
      expect(store.accounts).toHaveLength(1);
      expect(store.accounts[0].firebaseUid).toBe('firebase-ana');
    });

    it('AUTH-02: usuario Google nuevo sin fila Nest sigue 401 no sincronizado', async () => {
      const googleNew = 'mock:google-nuevo:nuevo@test.com:google.com';
      await expect(service.session(googleNew)).rejects.toBeInstanceOf(
        UnauthorizedException,
      );
      expect(store.accounts).toHaveLength(1);
    });
  });

  describe('AUD-02: correo verificado al vincular por correo', () => {
    it('register responde 401 EMAIL_NOT_VERIFIED y no crea el User', async () => {
      await expectEmailNotVerified(
        service.register(ATTACKER_TOKEN, anaRegistration),
      );
      expect(store.accounts).toHaveLength(0);
    });

    it('la persona real puede registrarse después con su correo verificado', async () => {
      await expectEmailNotVerified(
        service.register(ATTACKER_TOKEN, anaRegistration),
      );

      const profile = await service.register(ANA_TOKEN, anaRegistration);
      expect(profile.email).toBe('ana@test.com');
      expect(store.accounts).toHaveLength(1);
      expect(store.accounts[0].firebaseUid).toBe('firebase-ana');
    });

    it('session responde 401 EMAIL_NOT_VERIFIED aunque el UID ya tenga User', async () => {
      await service.register(ANA_TOKEN, anaRegistration);

      await expectEmailNotVerified(
        service.session('mock:firebase-ana:ana@test.com:unverified'),
      );
    });

    it('session de un correo sin verificar no revela si el correo está registrado', async () => {
      await service.register(ANA_TOKEN, anaRegistration);

      await expectEmailNotVerified(service.session(ATTACKER_TOKEN));
    });

    it('trata como no verificado un token sin el claim', async () => {
      const verifier: FirebaseTokenVerifier = {
        verifyIdToken: async () => ({ uid: 'uid-x', email: 'x@test.com' }),
      };
      const moduleRef = await Test.createTestingModule({
        providers: [
          AuthService,
          { provide: PrismaService, useValue: store },
          { provide: FIREBASE_TOKEN_VERIFIER, useValue: verifier },
        ],
      }).compile();

      await expectEmailNotVerified(
        moduleRef.get(AuthService).register('token', anaRegistration),
      );
      expect(store.accounts).toHaveLength(0);
    });

    it('Google (correo verificado) sigue el flujo normal', async () => {
      const google = 'mock:google-ana:ana@test.com:google.com';
      const profile = await service.register(google, anaRegistration);
      expect(profile.firebaseUid).toBe('google-ana');
      await expect(service.session(google)).resolves.toMatchObject({
        username: 'ana',
      });
    });

    it('logout no exige correo verificado (permite «Usar otra cuenta»)', async () => {
      await expect(service.logout(ATTACKER_TOKEN)).resolves.toBeUndefined();
    });
  });

  describe('disponibilidad Firebase', () => {
    it('repropaga ServiceUnavailableException sin enmascarar como 401', async () => {
      const unavailableVerifier: FirebaseTokenVerifier = {
        verifyIdToken: async () => {
          throw new ServiceUnavailableException(
            'Firebase Admin no configurado',
          );
        },
      };

      const moduleRef = await Test.createTestingModule({
        providers: [
          AuthService,
          { provide: PrismaService, useValue: store },
          { provide: FIREBASE_TOKEN_VERIFIER, useValue: unavailableVerifier },
        ],
      }).compile();

      const auth = moduleRef.get(AuthService);
      await expect(auth.session(ANA_TOKEN)).rejects.toBeInstanceOf(
        ServiceUnavailableException,
      );
    });
  });

  describe('notificaciones de seguridad (NOTIF-BE-02)', () => {
    it('dispara NEW_LOGIN en session y PASSWORD_CHANGED en confirmPasswordChanged', async () => {
      const loginCalls: Array<{
        userId: string;
        deviceLabel?: string;
      }> = [];
      const passwordCalls: string[] = [];

      const notificationEventsStub = {
        recordNewLoginIfNeeded: (
          userId: string,
          context?: { deviceLabel?: string },
        ) => {
          loginCalls.push({ userId, deviceLabel: context?.deviceLabel });
          return Promise.resolve(null);
        },
        recordPasswordChanged: (userId: string) => {
          passwordCalls.push(userId);
          return Promise.resolve(null);
        },
      };

      const moduleRef = await Test.createTestingModule({
        providers: [
          AuthService,
          { provide: PrismaService, useValue: store },
          {
            provide: FIREBASE_TOKEN_VERIFIER,
            useValue: new MockFirebaseTokenVerifier(),
          },
          {
            provide: NotificationEventsService,
            useValue: notificationEventsStub,
          },
        ],
      }).compile();

      const auth = moduleRef.get(AuthService);
      const registered = await auth.register(ANA_TOKEN, anaRegistration);

      const sessionUser = await auth.session(ANA_TOKEN, {
        deviceLabel: 'Pixel 8',
      });
      expect(sessionUser.id).toBe(registered.id);
      expect(loginCalls).toEqual([
        { userId: registered.id, deviceLabel: 'Pixel 8' },
      ]);

      await auth.confirmPasswordChanged(ANA_TOKEN);
      expect(passwordCalls).toEqual([registered.id]);
    });

    it('tolerancia a fallos: session responde con éxito aunque NotificationEventsService lance excepción', async () => {
      const failingNotifications = {
        recordNewLoginIfNeeded: () =>
          Promise.reject(new Error('Notification service down')),
        recordPasswordChanged: () =>
          Promise.reject(new Error('Notification service down')),
      };

      const moduleRef = await Test.createTestingModule({
        providers: [
          AuthService,
          { provide: PrismaService, useValue: store },
          {
            provide: FIREBASE_TOKEN_VERIFIER,
            useValue: new MockFirebaseTokenVerifier(),
          },
          {
            provide: NotificationEventsService,
            useValue: failingNotifications,
          },
        ],
      }).compile();

      const auth = moduleRef.get(AuthService);
      await auth.register(ANA_TOKEN, anaRegistration);

      const profile = await auth.session(ANA_TOKEN);
      expect(profile.username).toBe('ana');
      expect(profile.firebaseUid).toBe('firebase-ana');

      await expect(
        auth.confirmPasswordChanged(ANA_TOKEN),
      ).resolves.toBeUndefined();
    });

    it('confirmPasswordChanged rechaza con 401 si el usuario no está sincronizado', async () => {
      await expect(
        service.confirmPasswordChanged(BETO_TOKEN),
      ).rejects.toBeInstanceOf(UnauthorizedException);
    });
  });
});
