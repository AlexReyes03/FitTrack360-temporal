import 'package:fit_track_360/features/home/presentation/widgets/quick_actions_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-05 (#285): las tarjetas «Entrenar ahora» y «Rutinas» de Inicio no se
/// truncan («Entrenar aho…») en pantallas chicas ni con texto grande.
void main() {
  const labels = ['Entrenar ahora', 'Rutinas'];
  const subtitles = [
    'Registra tus series en vivo',
    'Entrena con tus plantillas',
  ];

  Widget host({required double width, required double scale}) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 900),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            // Mismo margen lateral que el contenido de Inicio.
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
            child: QuickActionsRow(
              title: null,
              actions: [
                QuickActionItem(
                  label: labels[0],
                  subtitle: subtitles[0],
                  icon: Icons.timer_outlined,
                  onTap: () {},
                ),
                QuickActionItem(
                  label: labels[1],
                  subtitle: subtitles[1],
                  icon: Icons.list_alt_rounded,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// El texto se ve completo: no se recorta con «…» y ninguna palabra es más
  /// ancha que su renglón (no se parte a media palabra).
  void expectFullyVisible(WidgetTester tester, String text) {
    final finder = find.text(text);
    expect(finder, findsOneWidget);
    final widget = tester.widget<Text>(finder);
    expect(widget.overflow, isNot(TextOverflow.ellipsis), reason: text);
    final paragraph = tester.renderObject<RenderParagraph>(finder);
    expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    final maxWidth = paragraph.constraints.maxWidth;
    for (final word in text.split(' ')) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: paragraph.text.style),
        textDirection: TextDirection.ltr,
        textScaler: paragraph.textScaler,
      )..layout();
      expect(
        painter.width,
        lessThanOrEqualTo(maxWidth),
        reason: '«$word» no cabe en ${maxWidth}px',
      );
      painter.dispose();
    }
  }

  for (final (device, width) in [
    ('iPhone SE (1.ª gen.)', 320.0),
    ('iPhone SE', 375.0),
    ('iPhone 17 Pro', 402.0),
  ]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('tarjetas completas en $device con texto al ${scale}x', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(host(width: width, scale: scale));

        expect(tester.takeException(), isNull);
        for (final text in [...labels, ...subtitles]) {
          expectFullyVisible(tester, text);
        }
      });
    }
  }

  Rect cardRect(WidgetTester tester, String label) => tester.getRect(
    find
        .ancestor(
          of: find.text(label),
          matching: find.byType(AnimatedContainer),
        )
        .first,
  );

  // Con la fuente de pruebas (cada glifo mide lo mismo que su tamaño) las
  // palabras son más anchas que en iOS, así que el caso de dos columnas se
  // prueba con una pantalla ancha.
  testWidgets('en dos columnas las tarjetas comparten la misma altura', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(width: 700, scale: 1.0));

    final first = cardRect(tester, labels[0]);
    final second = cardRect(tester, labels[1]);
    expect(first.top, second.top);
    expect(first.height, second.height);
    expect(second.left, greaterThan(first.right));
  });

  testWidgets('si una palabra no cabe en media pantalla pasa a una columna', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(width: 320, scale: 1.3));

    final first = cardRect(tester, labels[0]);
    final second = cardRect(tester, labels[1]);
    expect(second.top, greaterThan(first.bottom));
    expect(first.width, second.width);
  });
}
