import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// NUBE-01 (#347): `env/prod.json` es el archivo que usa el release
/// (`--dart-define-from-file=env/prod.json`). Debe apuntar a la API en AWS por
/// HTTPS (S2: sin tráfico en texto plano) y no llevar secretos.
void main() {
  late Map<String, dynamic> prod;

  setUpAll(() {
    prod = jsonDecode(File('env/prod.json').readAsStringSync())
        as Map<String, dynamic>;
  });

  test('API_BASE_URL de producción usa HTTPS, sin ruta ni barra final', () {
    final url = Uri.parse(prod['API_BASE_URL'] as String);
    expect(url.scheme, 'https');
    expect(url.host, isNotEmpty);
    expect(url.path, isEmpty);
    expect(prod['apiBaseUrl'], prod['API_BASE_URL']);
  });

  test('trae todas las llaves del contrato de env/example.json', () {
    final example = jsonDecode(File('env/example.json').readAsStringSync())
        as Map<String, dynamic>;
    expect(prod.keys, containsAll(example.keys));
  });
}
