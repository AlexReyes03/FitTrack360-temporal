import 'user_profile.dart';

/// La exportación (`GET /api/v1/users/me/export`) no existe o falló.
class ExportUnavailableException implements Exception {
  const ExportUnavailableException();

  @override
  String toString() => 'Exportación no disponible';
}

/// Resultado de `DELETE /users/me` (QA-06).
enum AccountDeletionResult {
  /// 204: se borraron los datos y la identidad de acceso.
  completed,

  /// 202: los datos ya se borraron; la identidad de acceso (Firebase) quedó
  /// pendiente y el servidor la borra en el siguiente inicio de sesión.
  identityPending,
}

/// Acceso al perfil del usuario autenticado.
abstract class ProfileRepository {
  /// Devuelve null si el API no tiene perfil que mostrar. El resumen
  /// histórico llega en [UserProfile.workoutCount], sin listar sesiones.
  Future<UserProfile?> fetchProfile();

  Future<UserProfile> updateProfile(ProfileUpdate update);

  /// JSON con los datos del usuario. Lanza [ExportUnavailableException] o
  /// `SessionExpiredException`.
  Future<String> exportData();

  /// Elimina la cuenta del usuario autenticado. Solo responde cuando el
  /// servidor confirmó el borrado de los datos.
  Future<AccountDeletionResult> deleteAccount();
}
