// Sensor "trinquete" de copy (issue #225, UX-05).
//
// Recorre los strings literales de `lib/` (sin comentarios ni imports) y
// cuenta tres tipos de errores de copy del glosario (`docs/copy/glosario.md`):
//
//   * sinAcento        -> palabras comunes escritas sin acento
//                         («sesion», «contrasena», «Minimo», «catalogo»…).
//   * sinSignoApertura -> preguntas sin «¿» («Olvidaste tu contraseña?»).
//   * tresPuntos       -> «...» en lugar del carácter «…».
//
// Mientras la fase C de #225 no termine, el sensor NO exige cero: compara
// contra `_baseline` y FALLA si algún conteo SUBE. Así nadie agrega copy
// nuevo con estos errores, y cada PR que corrija pantallas puede bajarla.
//
// Cómo bajar la línea base:
//   1. Corrige el copy según el glosario.
//   2. Corre `flutter test test/copy/copy_guard_test.dart`. Si un conteo bajó,
//      la salida lo indica («Línea base desactualizada») con el valor nuevo.
//   3. Sustituye ese valor en `_baseline` en el mismo PR. Nunca lo subas.
//
// Cuando todos los conteos lleguen a 0 este test se convierte en una
// prohibición total.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Línea base medida al abrir la fase A de #225 y bajada al valor real de
/// `main` el 2026-12-02. Solo puede bajar.
///
/// Los 2 «...» que quedan están en `profile_page.dart` («Eliminando
/// cuenta...») y `meal_item_form_page.dart` («Guardando...»); se corrigen
/// cuando entre el PR que hoy modifica esos archivos (#308).
const Map<String, int> _baseline = {
  'sinAcento': 0,
  'sinSignoApertura': 0,
  'tresPuntos': 2,
};

/// Palabras que en el copy de la app siempre llevan acento. Se excluyen las
/// que también existen sin acento con otro sentido («valida», «esta», «mas»).
const List<String> _unaccentedWords = [
  'sesion',
  'informacion',
  'contrasena',
  'contrasenas',
  'invalido',
  'invalida',
  'minimo',
  'minima',
  'maximo',
  'maxima',
  'numero',
  'numeros',
  'catalogo',
  'ubicacion',
  'recuperacion',
  'conexion',
  'autenticacion',
  'configuracion',
  'notificacion',
  'descripcion',
  'duracion',
  'metrica',
  'metricas',
  'electronico',
  'telefono',
  'codigo',
  'pagina',
  'limite',
  'rapido',
  'rapida',
  'todavia',
  'tambien',
  'despues',
  'aqui',
  'ultimo',
  'ultima',
  'dias',
  'proteina',
  'proteinas',
  'calorias',
  'kilometros',
  'ejercito',
  'intentalo',
  'continua',
  'registrate',
  'politica',
  'cronometro',
  'graficas',
  'grafica',
  'mas tarde',
  'esta registrado',
  'esta registrada',
];

final RegExp _stringLiteral = RegExp(
  r"'((?:[^'\\]|\\.)*)'|"
  r'"((?:[^"\\]|\\.)*)"',
);

final Map<String, RegExp> _patterns = {
  'sinAcento': RegExp(
    '(?<![A-Za-zÁÉÍÓÚáéíóúÑñÜü])(${_unaccentedWords.join('|')})'
    '(?![A-Za-zÁÉÍÓÚáéíóúÑñÜü])',
    caseSensitive: false,
  ),
  // Una pregunta en español abre con «¿». Solo cuenta el «?» que cierra
  // una frase (seguido de espacio o fin), no el de una URL con query.
  'sinSignoApertura': RegExp(r'^[^¿]*[A-Za-zÁÉÍÓÚáéíóúñ]\?(\s|$)'),
  'tresPuntos': RegExp(r'\.\.\.'),
};

/// Archivos cuyos strings no son copy de la UI.
const Map<String, String> _allowedFiles = {
  'lib/firebase_options.dart': 'Generado por FlutterFire.',
};

String _normalize(String path) => path.replaceAll(r'\', '/');

/// Quita comentarios de línea e imports para quedarse con código.
String _stripNonCode(String line) {
  final trimmed = line.trimLeft();
  if (trimmed.startsWith('//')) return '';
  if (trimmed.startsWith('import ') || trimmed.startsWith('export ')) {
    return '';
  }
  if (trimmed.startsWith('part ')) return '';
  return line;
}

/// Strings literales de una línea de código.
Iterable<String> stringsIn(String line) => _stripNonCode(line)
    .let((code) => _stringLiteral.allMatches(code).map((m) => m[1] ?? m[2]!));

/// Cuenta por tipo y por archivo los errores de copy en [root].
Map<String, Map<String, int>> scanCopy(Directory root) {
  final result = {for (final k in _patterns.keys) k: <String, int>{}};
  final files = root
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));
  for (final file in files) {
    final path = _normalize(file.path);
    if (_allowedFiles.containsKey(path)) continue;
    final strings = file.readAsLinesSync().expand(stringsIn).toList();
    for (final entry in _patterns.entries) {
      var count = 0;
      for (final text in strings) {
        count += entry.value.allMatches(text).length;
      }
      if (count > 0) result[entry.key]![path] = count;
    }
  }
  return result;
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

void main() {
  test('los patrones detectan errores de copy y respetan el correcto', () {
    final accent = _patterns['sinAcento']!;
    expect(accent.hasMatch('Iniciar sesion'), isTrue);
    expect(accent.hasMatch('Correo invalido'), isTrue);
    expect(accent.hasMatch('Minimo 8 caracteres'), isTrue);
    expect(accent.hasMatch('Intenta mas tarde'), isTrue);
    expect(accent.hasMatch('Iniciar sesión'), isFalse);
    expect(accent.hasMatch('Tus sesiones'), isFalse);
    expect(accent.hasMatch('Valida el formulario'), isFalse);
    expect(accent.hasMatch('sesionId'), isFalse);

    final question = _patterns['sinSignoApertura']!;
    expect(question.hasMatch('Olvidaste tu contraseña?'), isTrue);
    expect(question.hasMatch('¿Olvidaste tu contraseña?'), isFalse);
    expect(question.hasMatch('/api/v1/foods?query=x'), isFalse);
    expect(question.hasMatch(r'$_path?date=1'), isFalse);
    expect(question.hasMatch('No tienes cuenta? Crear cuenta'), isTrue);

    expect(_patterns['tresPuntos']!.hasMatch('Cargando...'), isTrue);
    expect(_patterns['tresPuntos']!.hasMatch('Cargando…'), isFalse);

    expect(stringsIn("  // 'Iniciar sesion'"), isEmpty);
    expect(stringsIn("import 'package:x/sesion.dart';"), isEmpty);
    expect(stringsIn("Text('Hola', key: Key(\"a\"))").toList(), ['Hola', 'a']);
  });

  test('los errores de copy en lib/ no superan la línea base', () {
    final scan = scanCopy(Directory('lib'));
    final failures = <String>[];
    final lowered = <String>[];

    for (final kind in _baseline.keys) {
      final perFile = scan[kind]!;
      final total = perFile.values.fold<int>(0, (a, b) => a + b);
      final base = _baseline[kind]!;
      if (total > base) {
        final top = perFile.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        failures.add(
          '$kind: $total casos (línea base $base, +${total - base}).\n'
          '  Corrige el copy según docs/copy/glosario.md.\n'
          '  Archivos con más casos:\n'
          '${top.take(10).map((e) => '    ${e.value.toString().padLeft(3)}  ${e.key}').join('\n')}',
        );
      } else if (total < base) {
        lowered.add("'$kind': $total, // antes $base");
      }
    }

    if (lowered.isNotEmpty) {
      debugPrint(
        'Línea base desactualizada: los errores de copy bajaron. Actualiza '
        '_baseline en test/copy/copy_guard_test.dart:\n'
        '  ${lowered.join('\n  ')}',
      );
    }

    expect(
      failures,
      isEmpty,
      reason:
          'Se agregó copy con errores del glosario:\n'
          '${failures.join('\n\n')}',
    );
  });
}
