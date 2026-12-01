/** Sustituto de `firebase-admin/auth` solo para Jest; ver ./app.ts. */

export type DecodedIdToken = {
  uid: string;
  email?: string;
  email_verified?: boolean;
};

type VerifyIdToken = (
  idToken: string,
  checkRevoked?: boolean,
) => Promise<DecodedIdToken>;

const defaultVerifyIdToken: VerifyIdToken = () => {
  throw new Error('firebase-admin no está disponible en pruebas');
};

let verifyIdTokenImpl: VerifyIdToken = defaultVerifyIdToken;

type DeleteUser = (uid: string) => Promise<void>;

const defaultDeleteUser: DeleteUser = async () => undefined;

let deleteUserImpl: DeleteUser = defaultDeleteUser;

/** Configura deleteUser para simular fallos o `auth/user-not-found`. */
export function __setDeleteUser(impl: DeleteUser): void {
  deleteUserImpl = impl;
}

/** Configura el comportamiento de verifyIdToken en pruebas del Admin verifier. */
export function __setVerifyIdToken(impl: VerifyIdToken): void {
  verifyIdTokenImpl = impl;
}

export function __resetFirebaseAdminAuth(): void {
  verifyIdTokenImpl = defaultVerifyIdToken;
  deleteUserImpl = defaultDeleteUser;
}

export const getAuth = (_app?: unknown) => ({
  verifyIdToken: (idToken: string, checkRevoked?: boolean) =>
    verifyIdTokenImpl(idToken, checkRevoked),
  deleteUser: (uid: string) => deleteUserImpl(uid),
  revokeRefreshTokens: async (_uid: string) => undefined,
});
