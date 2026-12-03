import 'dart:io';

import 'package:fit_track_360/features/meals/domain/macros.dart';
import 'package:fit_track_360/features/meals/domain/meal_entry.dart';
import 'package:fit_track_360/features/meals/domain/meal_item.dart';
import 'package:fit_track_360/features/meals/domain/meal_type.dart';
import 'package:fit_track_360/features/meals/presentation/meals_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../settings/fakes.dart' show FakeConnectivityService;
import '../fakes.dart';

/// Ancho lógico de un iPhone SE (2.ª/3.ª gen.): 375 × 667 pt.
const _iphoneSe = Size(375, 667);

/// Ancho más angosto que soporta la app (iPhone SE de 1.ª gen.): 320 pt. Con
/// el padding de tarjeta del DS (`cardPadding`, UX-01) aquí el texto siempre
/// se parte en varias líneas, que es el caso que vigila la prueba.
const _narrow = Size(320, 568);

Future<void> _pumpSummary(
  WidgetTester tester,
  Macros macros, {
  Size size = _iphoneSe,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final meals = FakeMealsRepository()
    ..stored.add(
      MealEntry(
        id: 'm1',
        mealType: MealType.breakfast,
        eatenAt: DateTime.now(),
        items: [
          MealItem(id: 'i1', name: 'Avena', servingG: 100, macros: macros),
        ],
      ),
    );
  await tester.pumpWidget(
    MaterialApp(
      home: MealsPage(
        mealsRepository: meals,
        foodsRepository: FakeFoodSearchRepository(),
        connectivityService: FakeConnectivityService(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Carga Roboto (la fuente por defecto de Material) desde el SDK de Flutter.
/// La fuente de prueba («FlutterTest», cada glifo es un cuadrado) mide casi el
/// doble que una fuente real y no reproduce dónde se parte la línea.
Future<void> _loadRoboto() async {
  final candidates = <String>[
    if (Platform.environment['FLUTTER_ROOT'] case final root?)
      '$root/bin/cache/artifacts/material_fonts',
  ];
  // flutter_tester vive en <flutter>/bin/cache/artifacts/engine/<plataforma>/.
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 6; i++) {
    candidates.add('${dir.path}/bin/cache/artifacts/material_fonts');
    candidates.add('${dir.path}/artifacts/material_fonts');
    dir = dir.parent;
  }
  final fonts = candidates
      .map((path) => File('$path/Roboto-Regular.ttf'))
      .where((file) => file.existsSync());
  if (fonts.isEmpty) {
    fail('No se encontró Roboto-Regular.ttf en el SDK de Flutter.');
  }
  final bytes = fonts.first.readAsBytesSync();
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

void main() {
  setUpAll(_loadRoboto);

  for (final macros in const [
    // Caso del simulador: «Grasa 6 g» dejaba la «g» sola en la 2.ª línea.
    Macros(kcal: 389, proteinG: 4, carbsG: 42, fatG: 6),
    Macros(kcal: 120, proteinG: 17, carbsG: 6, fatG: 6),
    Macros(kcal: 80, proteinG: 4, carbsG: 6, fatG: 0.5),
    Macros(kcal: 1450, proteinG: 120, carbsG: 250, fatG: 60),
  ]) {
    for (final (device, size) in const [
      ('iPhone SE', _iphoneSe),
      ('320 pt', _narrow),
    ]) {
      testWidgets(
        'QA-05: en $device el número y su «g» no se separan en «Consumido hoy» '
        '(P ${macros.proteinG}, C ${macros.carbsG}, G ${macros.fatG})',
        (tester) async {
          await _pumpSummary(tester, macros, size: size);

          final finder = find.textContaining(RegExp(r'^Proteína'));
          expect(finder, findsOneWidget);
          final paragraph = tester.renderObject<RenderParagraph>(finder);
          final text = paragraph.text.toPlainText();

          final amounts = RegExp(r'(\d+(?:\.\d+)?)\s(g)').allMatches(text);
          expect(amounts, hasLength(3));
          double lineTop(int offset) => paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: offset, extentOffset: offset + 1),
              )
              .first
              .top;
          // A 320 pt el texto sí se parte en varias líneas.
          if (size == _narrow) {
            expect(lineTop(text.length - 1), greaterThan(lineTop(0)));
          }
          for (final match in amounts) {
            final number = lineTop(match.start);
            final unit = lineTop(match.end - 1);
            expect(
              unit,
              number,
              reason: '«${match.group(0)}» quedó partido en dos líneas: $text',
            );
          }
        },
      );
    }
  }
}
