import 'package:fit_track_360/features/contact/domain/contact_picker.dart';
import 'package:fit_track_360/features/contact/presentation/send_to_contact_page.dart';
import 'package:fit_track_360/features/contact/presentation/send_to_contact_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/contact_fakes.dart';

void main() {
  const message = 'Mi progreso en FitTrack360 (últimos 30 días).';

  late FakeContactPicker picker;
  late FakeContactLauncher launcher;
  late FakeMessageSharer sharer;

  setUp(() {
    picker = FakeContactPicker();
    launcher = FakeContactLauncher();
    sharer = FakeMessageSharer();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SendToContactPage(
          message: message,
          picker: picker,
          launcher: launcher,
          sharer: sharer,
        ),
      ),
    );
  }

  String phoneFieldText(WidgetTester tester) => tester
      .widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('contact-phone-field')),
          matching: find.byType(TextField),
        ),
      )
      .controller!
      .text;

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('muestra el mensaje prellenado y explica el uso del número', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.text('Enviar a un contacto'), findsOneWidget);
    expect(find.text(message), findsOneWidget);
    expect(find.textContaining('no se guarda ni se sube'), findsOneWidget);
    expect(find.text('Enviar por WhatsApp'), findsOneWidget);
    expect(find.text('Enviar SMS'), findsOneWidget);
    expect(find.text('Llamar'), findsOneWidget);
  });

  testWidgets('el contacto elegido llena el número y muestra el nombre', (
    tester,
  ) async {
    picker.selection = const ContactSelection(
      name: 'Ana López',
      phones: ['55 1234 5678'],
    );
    await pumpPage(tester);

    await tapKey(tester, 'contact-pick-button');

    expect(phoneFieldText(tester), '55 1234 5678');
    expect(find.text('Para: Ana López'), findsOneWidget);

    await tapKey(tester, 'contact-whatsapp-button');
    expect(
      launcher.opened.single.uri.toString(),
      startsWith('https://wa.me/525512345678?text='),
    );
  });

  testWidgets('con varios números deja elegir uno en una hoja', (tester) async {
    picker.selection = const ContactSelection(
      name: 'Ana',
      phones: ['55 1111 1111', '33 2222 2222'],
    );
    await pumpPage(tester);

    await tapKey(tester, 'contact-pick-button');
    expect(find.text('Elige un número'), findsOneWidget);

    await tester.tap(find.text('33 2222 2222'));
    await tester.pumpAndSettle();

    expect(find.text('Elige un número'), findsNothing);
    expect(phoneFieldText(tester), '33 2222 2222');
  });

  testWidgets('sin número válido marca el campo y no abre nada', (
    tester,
  ) async {
    await pumpPage(tester);

    await tapKey(tester, 'contact-sms-button');
    expect(find.text(phoneRequiredMessage), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('contact-phone-field')),
        matching: find.byType(TextField),
      ),
      '1234',
    );
    await tapKey(tester, 'contact-sms-button');

    expect(find.text(phoneInvalidMessage), findsOneWidget);
    expect(launcher.opened, isEmpty);
  });

  testWidgets('el número escrito a mano abre SMS con +52', (tester) async {
    await pumpPage(tester);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('contact-phone-field')),
        matching: find.byType(TextField),
      ),
      '55 1234 5678',
    );
    await tapKey(tester, 'contact-sms-button');

    expect(launcher.opened.single.uri.scheme, 'sms');
    expect(launcher.opened.single.uri.path, '+525512345678');
  });

  testWidgets('sin WhatsApp avisa y «Compartir» abre la hoja del sistema', (
    tester,
  ) async {
    launcher.opens = false;
    await pumpPage(tester);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('contact-phone-field')),
        matching: find.byType(TextField),
      ),
      '5512345678',
    );

    await tapKey(tester, 'contact-whatsapp-button');

    expect(find.text(whatsappUnavailableMessage), findsOneWidget);
    final share = find.descendant(
      of: find.byKey(const Key('contact-notice')),
      matching: find.text('Compartir'),
    );
    await tester.ensureVisible(share);
    await tester.tap(share);
    await tester.pumpAndSettle();

    expect(sharer.shared, [message]);
  });

  testWidgets('si el selector no abre, avisa y el campo sigue disponible', (
    tester,
  ) async {
    picker.fails = true;
    await pumpPage(tester);

    await tapKey(tester, 'contact-pick-button');

    expect(find.text(contactPickerFailedMessage), findsOneWidget);
    expect(find.byKey(const Key('contact-phone-field')), findsOneWidget);
  });

  testWidgets('cumple las guías de accesibilidad', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPage(tester);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
