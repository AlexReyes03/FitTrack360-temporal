/// Verificación de correo de cuentas con correo y contraseña (AUD-02, I-13).
///
/// El backend responde 401 `EMAIL_NOT_VERIFIED` en `/auth/register` y
/// `/auth/session` mientras el ID token no traiga `email_verified: true`.
/// La app no muestra ese 401 como error: lleva a «Verifica tu correo».
library;

/// Ruta de «Verifica tu correo». `extra: true` indica que el correo se acaba
/// de enviar (registro) y el reenvío arranca con espera.
const appVerifyEmailPath = '/verificar-correo';

/// `code` del cuerpo de error de Nest para un correo sin verificar.
const emailNotVerifiedCode = 'EMAIL_NOT_VERIFIED';

/// La sesión de Firebase existe, pero su correo aún no está verificado.
///
/// La lanzan el registro (después de enviar el correo de verificación) y el
/// inicio de sesión. No es un error para la UI: la pantalla navega a
/// [appVerifyEmailPath].
class EmailVerificationRequiredException implements Exception {
  const EmailVerificationRequiredException({this.email});

  final String? email;

  @override
  String toString() => 'EmailVerificationRequiredException';
}

/// Datos del formulario de registro que esperan a que se verifique el correo
/// para crear el perfil en Nest. Se guardan por `uid` para sobrevivir a que
/// la app se cierre mientras la persona abre el enlace.
class PendingRegistration {
  const PendingRegistration({
    required this.uid,
    required this.username,
    required this.displayName,
    required this.privacyNoticeVersion,
    this.createdByRegistration = true,
  });

  final String uid;
  final String username;
  final String displayName;
  final String privacyNoticeVersion;

  /// `true` si la cuenta de Firebase se creó en este registro. `false` si ya
  /// existía sin verificar (QA-11): «Usar otra cuenta» no la borra.
  final bool createdByRegistration;

  Map<String, String> toJson() => {
    'uid': uid,
    'username': username,
    'displayName': displayName,
    'privacyNoticeVersion': privacyNoticeVersion,
    'createdByRegistration': '$createdByRegistration',
  };

  /// `null` si el JSON está incompleto.
  static PendingRegistration? fromJson(Map<String, dynamic> json) {
    final uid = json['uid'];
    final username = json['username'];
    final displayName = json['displayName'];
    final version = json['privacyNoticeVersion'];
    if (uid is! String ||
        username is! String ||
        displayName is! String ||
        version is! String) {
      return null;
    }
    return PendingRegistration(
      uid: uid,
      username: username,
      displayName: displayName,
      privacyNoticeVersion: version,
      // Registros guardados antes de QA-11 siempre crearon la cuenta.
      createdByRegistration: json['createdByRegistration'] != 'false',
    );
  }
}

/// Almacén del registro pendiente (uno a la vez, el de la última cuenta).
abstract interface class PendingRegistrationStore {
  /// El registro pendiente de [uid], o `null` si no hay o es de otra cuenta.
  Future<PendingRegistration?> read(String uid);

  Future<void> save(PendingRegistration registration);

  Future<void> clear();
}

/// Hora del último envío del correo de verificación por correo electrónico
/// (QA-11). La espera de «Reenviar correo» se respeta aunque la app se
/// cierre y se vuelva a abrir.
abstract interface class VerificationEmailSendLog {
  /// Último envío a [email], o `null` si no hay registro (o es de otro
  /// correo).
  Future<DateTime?> lastSentAt(String email);

  Future<void> recordSent(String email, DateTime at);
}

/// Acciones de «Verifica tu correo» sobre la sesión actual.
abstract interface class EmailVerificationRepository {
  /// Correo de la cuenta con sesión, o `null` si no hay sesión.
  String? get pendingEmail;

  /// Envía (o reenvía) el correo de verificación de Firebase.
  Future<void> sendVerificationEmail();

  /// Recarga el usuario y, si ya está verificado, fuerza un ID token nuevo
  /// para que traiga `email_verified: true`. Devuelve si está verificado.
  Future<bool> refreshVerification();

  /// Con el correo verificado, crea el perfil pendiente o resuelve la sesión
  /// en Nest.
  Future<void> completeSignIn();

  /// «Usar otra cuenta»: cierra la sesión. Si la cuenta se creó en este
  /// registro y nunca tuvo perfil, también la borra para liberar el correo.
  Future<void> useAnotherAccount();
}
