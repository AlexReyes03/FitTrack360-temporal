import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/features/routines/data/routines_reader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_routines_reader.dart';
import 'support/routines_test_app.dart';

const _longName =
    'Pierna y espalda: fuerza con barra para la temporada de invierno';

/// QA-16 (N-05): el nombre largo de la rutina se ve completo en su detalle,
/// sin «…», en un iPhone de 6.1" (393 × 852 pt).
void main() {
  testWidgets('el título muestra el nombre completo en varios renglones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final reader = FakeRoutinesReader(
      detail: RoutineDetail.fromJson({
        'id': 'r1',
        'name': _longName,
        'notes': null,
        'exercises': const <Map<String, dynamic>>[],
      }),
    );

    await tester.pumpWidget(
      routinesTestApp(reader, initialLocation: '/app/rutinas/r1'),
    );
    await tester.pumpAndSettle();

    final header = tester.widget<PageHeader>(find.byType(PageHeader));
    expect(header.wrapTitle, isTrue);
    expect(header.singleLineTitle, isFalse);

    final title = find.descendant(
      of: find.byType(PageHeader),
      matching: find.text(_longName),
    );
    expect(title, findsOneWidget);
    final text = tester.widget<Text>(title);
    expect(text.maxLines, isNull);
    expect(text.overflow, isNot(TextOverflow.ellipsis));

    // Ocupa más de dos renglones y no se corta.
    final paragraph = tester.renderObject<RenderParagraph>(title);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PageHeader por defecto sigue en dos renglones con «…»', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PageHeader(title: _longName, showBack: false)),
      ),
    );
    final text = tester.widget<Text>(find.text(_longName));
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
  });
}
