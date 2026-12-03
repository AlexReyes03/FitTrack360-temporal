import 'package:fit_track_360/features/contact/data/system_contact_picker_service.dart';
import 'package:fit_track_360/features/contact/domain/contact_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('system_contact_picker');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  void respond(Object? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return handler(call);
    });
  }

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('pide solo nombre y teléfono de un contacto', () async {
    respond((_) => const []);

    await SystemContactPickerService().pickPhone();

    final args = calls.single.arguments as Map;
    expect(calls.single.method, 'pickContacts');
    expect(args['fields'], unorderedEquals(['name', 'phone']));
    expect(args['allowMultiple'], isFalse);
  });

  test('devuelve el nombre y los teléfonos no vacíos', () async {
    respond(
      (_) => [
        {
          'id': '1',
          'displayName': ' Ana López ',
          'phones': [
            {'value': ' 55 1234 5678 '},
            {'value': ''},
            {'value': '+1 415 555 2671'},
          ],
        },
      ],
    );

    final selection = await SystemContactPickerService().pickPhone();

    expect(selection?.name, 'Ana López');
    expect(selection?.phones, ['55 1234 5678', '+1 415 555 2671']);
  });

  test('cancelar devuelve null', () async {
    respond((_) => const []);

    expect(await SystemContactPickerService().pickPhone(), isNull);
  });

  test('un error de la plataforma se traduce a no disponible', () async {
    respond((_) => throw PlatformException(code: 'activity_unavailable'));

    expect(
      SystemContactPickerService().pickPhone(),
      throwsA(isA<ContactPickerUnavailableException>()),
    );
  });
}
