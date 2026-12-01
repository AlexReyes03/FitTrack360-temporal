import '../data/exercise.dart';

/// Nombre de un ejercicio tal como se muestra en pantalla: sin espacios
/// sobrantes y con la inicial en mayúscula («barbell squat» → «Barbell squat»).
///
/// Es solo presentación: el dato guardado (catálogo, rutinas y sesiones) no
/// cambia. El resto del texto se conserva para no alterar siglas.
String exerciseDisplayName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return trimmed;
  return trimmed[0].toUpperCase() + trimmed.substring(1);
}

/// Título visible de un ejercicio del catálogo: `nameEs` si existe, si no el
/// nombre original, con la inicial en mayúscula.
String exerciseTitle(Exercise exercise) {
  final translated = exercise.nameEs?.trim();
  return exerciseDisplayName(
    translated != null && translated.isNotEmpty ? translated : exercise.name,
  );
}
