// Spec O7 (#344, enunciado 4.3 O7 y 4.4) -> pruebas:
// - Normaliza el número y arma `https://wa.me/` (con lada 52 si faltaba) o
//   `sms:` con el texto; sin READ_CONTACTS, SEND_SMS ni CALL_PHONE.
// - Elegir contacto con el selector del sistema y enviar por WhatsApp o SMS.
// - Degradación: sin selector o con número inválido se escribe a mano; si la
//   app de mensajes no abre, se sugiere «Compartir».
import 'package:fit_track_360/core/contacts/contact_messaging.dart';
import 'package:fit_track_360/core/contacts/send_to_contact.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePicker implements ContactPicker {
  _FakePicker({this.contact, this.unavailable = false});

  PickedContact? contact;
  bool unavailable;
  int calls = 0;

  @override
  Future<PickedContact?> pickPhone() async {
    calls++;
    if (unavailable) throw const ContactPickerUnavailable();
    return contact;
  }
}

class _FakeLauncher implements MessageLauncher {
  _FakeLauncher({this.opens = true});

  bool opens;
  final sent = <({MessageChannel channel, String phone, String text})>[];

  @override
  Future<bool> open({
    required MessageChannel channel,
    required String phone,
    required String text,
  }) async {
    sent.add((channel: channel, phone: phone, text: text));
    return opens;
  }
}

void main() {
  group('números y URI', () {
    test('normalizePhone limpia espacios, guiones y paréntesis', () {
      expect(normalizePhone('(777) 123-4567'), '7771234567');
      expect(normalizePhone('+52 1 777 123 4567'), '+5217771234567');
      expect(normalizePhone('123'), isNull);
      expect(normalizePhone('1234567890123456'), isNull);
    });

    test('wa.me usa formato internacional sin «+»', () {
      expect(whatsappNumber('7771234567'), '527771234567');
      expect(whatsappNumber('+14155550100'), '14155550100');
      final uri = messageUri(
        channel: MessageChannel.whatsapp,
        phone: '7771234567',
        text: 'Hola y adiós',
      );
      expect(uri.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/527771234567');
      expect(uri.queryParameters['text'], 'Hola y adiós');
    });

    test('sms: lleva el número y el cuerpo', () {
      final uri = messageUri(
        channel: MessageChannel.sms,
        phone: '+527771234567',
        text: 'Resumen',
      );
      expect(uri.scheme, 'sms');
      expect(uri.path, '+527771234567');
      expect(uri.queryParameters['body'], 'Resumen');
    });

    test('UrlMessageLauncher devuelve false si el sistema falla', () async {
      final launcher = UrlMessageLauncher(
        launch: (_) async => throw Exception(),
      );
      expect(
        await launcher.open(
          channel: MessageChannel.sms,
          phone: '7771234567',
          text: 't',
        ),
        isFalse,
      );
    });

    test('SystemContactPicker usa el canal y no pide permisos', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('fittrack360/contact_picker');
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            return {'phone': '777 123 4567', 'name': 'Luis'};
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final contact = await SystemContactPicker().pickPhone();
      expect(calls, ['pickPhone']);
      expect(contact!.phone, '777 123 4567');
      expect(contact.name, 'Luis');
    });
  });

  group('flujo «Enviar a un contacto»', () {
    late _FakePicker picker;
    late _FakeLauncher launcher;

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => sendTextToContact(
                  context,
                  text: 'Entrené 45 min',
                  picker: picker,
                  launcher: launcher,
                ),
                child: const Text('Enviar'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Enviar'));
      await tester.pumpAndSettle();
    }

    testWidgets('contacto del selector y WhatsApp', (tester) async {
      picker = _FakePicker(
        contact: const PickedContact(phone: '777-123-4567', name: 'Luis'),
      );
      launcher = _FakeLauncher();
      await open(tester);

      await tester.tap(find.text('Elegir de mis contactos'));
      await tester.pumpAndSettle();
      expect(find.text('Enviar a Luis'), findsOneWidget);
      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();

      expect(launcher.sent.single.channel, MessageChannel.whatsapp);
      expect(launcher.sent.single.phone, '7771234567');
      expect(launcher.sent.single.text, 'Entrené 45 min');
    });

    testWidgets('cancelar el selector no envía nada', (tester) async {
      picker = _FakePicker();
      launcher = _FakeLauncher();
      await open(tester);
      await tester.tap(find.text('Elegir de mis contactos'));
      await tester.pumpAndSettle();
      expect(launcher.sent, isEmpty);
      expect(find.text('Escribe el número'), findsNothing);
    });

    testWidgets('sin selector: avisa y permite escribir el número', (
      tester,
    ) async {
      picker = _FakePicker(unavailable: true);
      launcher = _FakeLauncher();
      await open(tester);
      await tester.tap(find.text('Elegir de mis contactos'));
      await tester.pumpAndSettle();

      expect(find.text('Escribe el número'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('send-contact-phone')), '12');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Escribe un número de 10 dígitos o con lada.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('send-contact-phone')),
        '7771234567',
      );
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mensaje de texto (SMS)'));
      await tester.pumpAndSettle();

      expect(launcher.sent.single.channel, MessageChannel.sms);
      expect(launcher.sent.single.phone, '7771234567');
    });

    testWidgets('si la app de mensajes no abre, sugiere «Compartir»', (
      tester,
    ) async {
      picker = _FakePicker(
        contact: const PickedContact(phone: '7771234567', name: 'Luis'),
      );
      launcher = _FakeLauncher(opens: false);
      await open(tester);
      await tester.tap(find.text('Elegir de mis contactos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();
      expect(find.textContaining('usa «Compartir»'), findsOneWidget);
    });
  });
}
