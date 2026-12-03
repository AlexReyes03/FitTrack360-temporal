# auth

Autenticación: registro, inicio de sesión, sesión, recuperación de contraseña y Google (AUTH-02).

## Flujo y UX (#230)

- Copy: `domain/auth_messages.dart` (fuente: `docs/copy/auth-strings.md`).
- Errores: `presentation/auth_error_messages.dart` (`describeAuthError`) traduce respuestas de Nest por status y códigos de Firebase (`AuthMessages.forFirebaseCode`); nunca muestra `e.message` crudo.
- ViewModels: `presentation/auth_view_models.dart` (`LoginViewModel`, `RegisterViewModel`, `ForgotPasswordViewModel`) con `AsyncState`.
- Navegación: `backToLogin` hace `pop` o `go('/login')`; login pasa el correo a `/forgot-password` por `extra`; `/aviso-privacidad` es pública.
- Splash: sin sesión va directo a `/login`.

## AUTH-02 Google

- UI: `presentation/widgets/google_sign_in_section.dart` en login/registro.
- Logica: `FirebaseAuthService.loginWithGoogle` + `GoogleSignInGateway`.
- Nest: `POST /auth/session` (existente / conflicto por correo) y `POST /auth/register` para el primer Google con consentimiento.
- Config: `GOOGLE_WEB_CLIENT_ID` via `--dart-define`, SHA en Console, checklist seccion 10.
- `google_sign_in` 7.2.0 (fijo; GoogleSignIn-iOS 9+/AppCheck 12, compatible con firebase-ios-sdk 13). `GoogleSignIn.instance.initialize` se llama una vez por proceso y `authenticate()` solo pide idToken.
- Errores (`GoogleSignInException`): `canceled` es cancelacion silenciosa; `unknownError` de red muestra error de conexion; el resto (configuracion de cliente/SDK, DEVELOPER_ERROR, sin UI) se muestra como "no disponible" en español.
- Flujo por status HTTP de Nest: `classifyAuthApiFailure` (401 no sincronizado, cuenta eliminada o token inválido; 409 correo/usuario/UID).
- Identidad huérfana (QA-06, I-12): si `/auth/session` falla, el login cierra la sesión de Firebase y, sin perfil, muestra «Crear perfil». El registro con un correo que ya existe en Firebase inicia sesión con esa contraseña y recrea el perfil si no existe (o da de alta de nuevo si el servidor terminó de borrar la identidad); nunca borra esa identidad. «Crear perfil» abre el registro con el correo ya escrito (QA-11). Con otra contraseña, el mensaje pide iniciar sesión o recuperar la contraseña.
- Correo existente sin verificar (QA-11): si la identidad de Firebase existe y la contraseña coincide pero el correo no está verificado, el registro guarda este registro como pendiente (`createdByRegistration: false`), reenvía el correo y lleva a «Verifica tu correo» con la sesión viva. «Usar otra cuenta» no borra esa identidad.
- Username: primero el derivado del correo; tras colision, sufijo aleatorio `_NNNN` (hasta 5 intentos, max 30 chars).
- Si el alta falla y el usuario Firebase se creo en este flujo, se borra (igual que AUTH-01).

## AUD-02 Correo verificado (I-13)

Nest responde 401 `EMAIL_NOT_VERIFIED` en `/auth/register` y `/auth/session` si el ID token no trae `email_verified: true`.

- Registro con correo y contraseña (`FirebaseAuthService.register`): crea la cuenta de Firebase, guarda el registro pendiente (`PendingRegistrationStore`: usuario, nombre y versión del aviso, sin contraseña) y envía `sendEmailVerification`. Termina con `EmailVerificationRequiredException`, y la pantalla va a `/verificar-correo` con `extra: true`. Si el envío falla, borra la cuenta recién creada.
- Inicio de sesión: si `currentUser.emailVerified` es `false`, no llama a Nest y lanza la misma excepción. La sesión de Firebase se conserva y la pantalla va a `/verificar-correo`. Un 401 `EMAIL_NOT_VERIFIED` de Nest (`AuthApiFailure.emailNotVerified`, por `AuthApiException.errorCode`) se trata igual.
- «Verifica tu correo» (`email_verification_page.dart` + `EmailVerificationViewModel`, contrato `domain/email_verification.dart`):
  - «Ya lo verifiqué»: `reload()`, `getIdToken(true)` y luego crea el perfil pendiente (con sufijo `_NNNN` si el usuario ya se ocupó) o resuelve la sesión.
  - «Reenviar correo»: espera 60 s entre envíos, también después de un fallo. La hora del último envío por correo se guarda en el almacenamiento seguro (`VerificationEmailSendLog`), así la espera sigue al cerrar y volver a abrir la app (QA-11).
  - «Usar otra cuenta»: cierra la sesión. Si la cuenta se creó en este registro y nunca tuvo perfil, también la borra para liberar el correo.
- Router: con el correo sin verificar (`EmailVerificationStatusProvider` en `FirebaseSessionStorage`), `/app*` y las pantallas de auth redirigen a `/verificar-correo`. Sin sesión, esa ruta lleva a `/login`; con el correo ya verificado, a `/app`.
- Google no cambia: entrega correos verificados.
