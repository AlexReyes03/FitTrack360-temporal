import 'dart:io';

import 'package:fit_track_360/app/app.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/design_system/tokens/app_typography.dart';
import 'package:fit_track_360/features/home/presentation/app_shell_page.dart';
import 'package:fit_track_360/features/home/presentation/widgets/glass_bottom_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Barra inferior en iPhone: las 6 etiquetas se leen completas.
///
/// En un iPhone 17 (402 pt, texto normal) se cortaban «Ejercic…» y «Progre…»
/// porque la etiqueta se medía con otra fuente que la que se pintaba. La
/// prueba carga Roboto (la del SDK, disponible en CI) en las familias de
/// Android (`Roboto`) y de iOS (`CupertinoSystemText`) y revisa cada
/// etiqueta, con cada destino seleccionado (negrita), en 360, 393 y 402 pt,
/// con texto normal y al 1.3×.
///
/// SF Pro Text mide hasta ~10 % más que Roboto con estas etiquetas, así que
/// además se exige ese margen: lo que cabe aquí con 10 % de holgura cabe en
/// el iPhone.
const double _sfProHeadroom = 1.10;

const _widths = <double>[360, 393, 402];
const _scales = <double>[1, 1.3];
const _minFontSize = 11.0;

Future<void> _loadRoboto() async {
  final dirs = <String>[
    if (Platform.environment['FLUTTER_ROOT'] case final root?)
      '$root/bin/cache/artifacts/material_fonts',
  ];
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 6; i++) {
    dirs.add('${dir.path}/bin/cache/artifacts/material_fonts');
    dirs.add('${dir.path}/artifacts/material_fonts');
    dir = dir.parent;
  }
  final fontsDir = dirs.firstWhere(
    (path) => File('$path/Roboto-Medium.ttf').existsSync(),
    orElse: () => fail('No se encontró Roboto en el SDK de Flutter.'),
  );
  for (final family in ['Roboto', 'CupertinoSystemText']) {
    final loader = FontLoader(family);
    for (final file in ['Roboto-Regular', 'Roboto-Medium', 'Roboto-Bold']) {
      final bytes = File('$fontsDir/$file.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

Future<void> _pumpBar(
  WidgetTester tester, {
  required TargetPlatform platform,
  required double width,
  required double textScale,
  required int selectedIndex,
}) async {
  tester.view.physicalSize = Size(width, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: fitTrackDarkTheme.copyWith(platform: platform),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            backgroundColor: AppColors.bgDeep,
            body: const SizedBox.expand(),
            bottomNavigationBar: GlassBottomNavBar(
              destinations: appShellDestinations,
              selectedIndex: selectedIndex,
              onDestinationSelected: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
}

RenderParagraph _paragraph(WidgetTester tester, String label) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(GlassBottomNavBar),
        matching: find.text(label),
      ),
    );

double _widthAt(RenderParagraph paragraph, double fontSize) {
  final painter = TextPainter(
    text: TextSpan(
      text: paragraph.text.toPlainText(),
      style: paragraph.text.style!.copyWith(fontSize: fontSize),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

void main() {
  setUpAll(_loadRoboto);

  test('las 6 etiquetas siguen los nombres del glosario', () {
    expect(appShellDestinations.map((d) => d.label), [
      'Inicio',
      'Entrenos',
      'Comidas',
      'Ejercicios',
      'Progreso',
      'Perfil',
    ]);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final width in _widths) {
      for (final scale in _scales) {
        testWidgets(
          '${platform.name} ${width.toInt()} pt, texto ${scale}x: ninguna '
          'etiqueta se corta',
          (tester) async {
            for (
              var selected = 0;
              selected < appShellDestinations.length;
              selected++
            ) {
              await _pumpBar(
                tester,
                platform: platform,
                width: width,
                textScale: scale,
                selectedIndex: selected,
              );
              for (final destination in appShellDestinations) {
                final label = destination.label;
                final where = '«$label» (seleccionado: $selected)';
                final paragraph = _paragraph(tester, label);
                final style = paragraph.text.style!;
                final available = paragraph.constraints.maxWidth;

                expect(
                  paragraph.didExceedMaxLines,
                  isFalse,
                  reason: '$where se corta con elipsis',
                );
                expect(
                  style.fontSize,
                  greaterThanOrEqualTo(_minFontSize),
                  reason: '$where baja del mínimo legible',
                );
                // Con texto normal no hace falta reducir la letra.
                if (scale == 1) {
                  expect(
                    style.fontSize,
                    AppTypography.navLabel.fontSize,
                    reason: '$where se redujo con texto normal',
                  );
                }
                // Holgura para SF Pro: cabe aun en el tamaño mínimo.
                expect(
                  _widthAt(paragraph, _minFontSize) * _sfProHeadroom,
                  lessThanOrEqualTo(available),
                  reason: '$where no deja margen para SF Pro',
                );
                if (scale == 1) {
                  expect(
                    _widthAt(paragraph, style.fontSize!) * _sfProHeadroom,
                    lessThanOrEqualTo(available),
                    reason: '$where no deja margen para SF Pro',
                  );
                }
              }
            }
          },
        );
      }
    }
  }

  group('navLabelFontSize', () {
    const style = TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700);

    double fit(double maxWidth) => navLabelFontSize(
      text: 'Ejercicios',
      style: style,
      preferredSize: 15,
      maxWidth: maxWidth,
      textDirection: TextDirection.ltr,
    );

    test('usa el tamaño preferido si cabe', () {
      expect(fit(500), 15);
    });

    test('reduce hasta que el texto medido cabe', () {
      final size = fit(55);
      expect(size, lessThan(15));
      final painter = TextPainter(
        text: TextSpan(
          text: 'Ejercicios',
          style: style.copyWith(fontSize: size),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(painter.width, lessThanOrEqualTo(55));
      painter.dispose();
    });

    test('nunca baja del mínimo legible', () {
      expect(fit(5), _minFontSize);
    });
  });
}
