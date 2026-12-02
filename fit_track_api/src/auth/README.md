# Auth (Firebase Auth + PostgreSQL)

Si un recurso no pertenece al usuario autenticado, la API responde **404 Not Found**.
No uses 403 para ownership: un 403 confirma que el recurso existe.

## Flujo AUTH-01

1. Flutter autentica con Firebase Auth (email/password).
2. Envía el **ID token** como `Authorization: Bearer …`.
3. `POST /auth/register` crea el `User` en Postgres con `firebaseUid`.
4. `POST /auth/session` resuelve el `User` tras login.
5. `FirebaseAuthGuard` verifica el ID token y adjunta `request.user.sub` (= id Postgres).

## Modos

| `FIREBASE_AUTH_MODE` | Comportamiento |
| --- | --- |
| `admin` (default) | `firebase-admin` con project + service account |
| `mock` | Acepta tokens `mock:<uid>:<email>` (tests/CI). Prohibido con `NODE_ENV=production`: la API no arranca (AUD-01) |

En modo mock el correo cuenta como verificado. Para simular uno sin verificar se agrega el segmento `unverified`: `mock:<uid>:<email>:unverified` o `mock:<uid>:<email>:<provider>:unverified`.

## Correo verificado (AUD-02, I-13)

`POST /auth/register` y `POST /auth/session` vinculan la cuenta por correo, así que exigen el claim `email_verified === true` del ID token. Si no lo trae responden **401** con este cuerpo:

```json
{ "code": "EMAIL_NOT_VERIFIED", "message": "Verifica tu correo electrónico para continuar.", "requestId": "…" }
```

- El verificador (`firebase-admin.verifier.ts` y el mock) solo expone el claim en `VerifiedFirebaseToken.emailVerified`. Si el claim falta, cuenta como no verificado.
- La regla vive en `AuthService` (`assertEmailVerified`), no en el verificador ni en `FirebaseAuthGuard`. Así `POST /auth/logout` sigue funcionando para una cuenta sin verificar (la app la usa en «Usar otra cuenta»). Las rutas protegidas tampoco cambian, porque resuelven al usuario por `firebaseUid` y nunca por correo. Con esta regla, solo un correo verificado puede crear una fila de `User`.
- Google Sign-In entrega correos verificados, así que su flujo no cambia.
- En la app, el registro con correo y contraseña envía el correo de verificación y lleva a «Verifica tu correo» (`/verificar-correo`). Ver `fit_track_360/lib/features/auth/README.md`.

Ver checklist manual: `docs/task-planning/firebase-auth-manual-checklist.md`.
