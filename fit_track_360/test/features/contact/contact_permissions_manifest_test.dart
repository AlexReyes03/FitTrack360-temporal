import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// O7 sin permisos de contactos ni de llamadas (enunciado 4.4,
/// docs/permisos.md): el manifiesto los quita aunque un plugin los agregue y
/// declara la visibilidad de las apps que abre.
void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();
  final infoPlist = File('ios/Runner/Info.plist').readAsStringSync();

  RegExpMatch? permission(String name) => RegExp(
    r'<uses-permission\s+android:name="android\.permission\.' +
        name +
        r'"([^>]*)/>',
  ).firstMatch(manifest);

  for (final name in ['READ_CONTACTS', 'CALL_PHONE']) {
    test('$name solo aparece para quitarlo del manifiesto fusionado', () {
      final match = permission(name);
      expect(match, isNotNull, reason: 'falta tools:node="remove" de $name');
      expect(match!.group(1), contains('tools:node="remove"'));
    });
  }

  test('SEND_SMS y READ_SMS no se declaran', () {
    expect(permission('SEND_SMS'), isNull);
    expect(permission('READ_SMS'), isNull);
  });

  test('<queries> declara sms:, tel: y https://wa.me/', () {
    final queries = RegExp(r'<queries>([\s\S]*)</queries>')
        .firstMatch(manifest)!
        .group(1)!;
    expect(queries, contains('android:scheme="sms"'));
    expect(queries, contains('android:scheme="tel"'));
    expect(queries, contains('android:host="wa.me"'));
  });

  test('Info.plist consulta sms y tel sin pedir acceso a contactos', () {
    final schemes = RegExp(
      r'<key>LSApplicationQueriesSchemes</key>\s*<array>([\s\S]*?)</array>',
    ).firstMatch(infoPlist)?.group(1);
    expect(schemes, contains('<string>sms</string>'));
    expect(schemes, contains('<string>tel</string>'));
    expect(infoPlist, isNot(contains('NSContactsUsageDescription')));
  });
}
