import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/design_system/components/text_link.dart';
import 'package:fit_track_360/features/meals/domain/food_item.dart';
import 'package:fit_track_360/features/meals/domain/food_search_repository.dart';
import 'package:fit_track_360/features/meals/domain/macros.dart';
import 'package:fit_track_360/features/meals/presentation/food_search_page.dart';
import 'package:fit_track_360/features/meals/presentation/food_search_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../settings/fakes.dart' show FakeConnectivityService;

/// Búsqueda de alimentos en el design system (UX-02/03/06, retoma #245).

const _oats = FoodItem(
  fdcId: 1,
  name: 'Oats',
  baseServingG: 100,
  macros: Macros(kcal: 380, proteinG: 13, carbsG: 68, fatG: 7),
);

/// Repositorio con puerta para ver el estado de carga.
class _GatedFoods implements FoodSearchRepository {
  Completer<List<FoodItem>>? gate;
  List<FoodItem> results = const [];
  Object? error;

  @override
  Future<List<FoodItem>> search(String query) async {
    final pending = gate;
    if (pending != null) return pending.future;
    if (error != null) throw error!;
    return results;
  }
}

Future<void> _pump(
  WidgetTester tester,
  FoodSearchRepository foods, {
  FakeConnectivityService? connectivity,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: FoodSearchPage(
        repository: foods,
        connectivityService: connectivity ?? FakeConnectivityService(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(const Key('food-search')),
      matching: find.byType(TextField),
    ),
    query,
  );
  await tester.pump(FoodSearchViewModel.debounceDuration);
}

void main() {
  testWidgets('usa PageHeader con «Volver» de 48 dp', (tester) async {
    await _pump(tester, _GatedFoods());

    expect(find.widgetWithText(PageHeader, 'Agregar alimento'), findsOneWidget);
    final back = tester.getSize(find.byType(GlassBackButton));
    expect(back.width, greaterThanOrEqualTo(48));
    expect(back.height, greaterThanOrEqualTo(48));
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('sin red muestra el banner offline común', (tester) async {
    await _pump(
      tester,
      _GatedFoods(),
      connectivity: FakeConnectivityService(online: false),
    );
    expect(find.text('Sin conexión'), findsOneWidget);
  });

  testWidgets('mientras busca muestra la vista común de carga', (tester) async {
    final foods = _GatedFoods()..gate = Completer();
    await _pump(tester, foods);

    await _search(tester, 'oats');
    await tester.pump();

    expect(find.byType(RemoteLoadingView), findsOneWidget);
    expect(find.text('Buscando alimentos…'), findsOneWidget);

    foods.gate!.complete(const [_oats]);
    await tester.pumpAndSettle();
    expect(find.byType(RemoteLoadingView), findsNothing);
    expect(find.text('Oats'), findsOneWidget);
  });

  testWidgets('sin resultados usa el vacío común y ofrece captura manual', (
    tester,
  ) async {
    await _pump(tester, _GatedFoods());

    await _search(tester, 'zzz');
    await tester.pumpAndSettle();

    expect(find.byType(RemoteEmptyView), findsOneWidget);
    expect(find.text('Sin resultados'), findsOneWidget);
    final manual = find.byKey(const Key('open-manual'));
    expect(tester.widget(manual), isA<SecondaryButton>());
    expect(tester.getSize(manual).height, greaterThanOrEqualTo(48));
    // La acción solo aparece una vez (no también como enlace).
    expect(find.text('Captura manual'), findsOneWidget);
  });

  testWidgets('con la búsqueda caída usa el error común', (tester) async {
    await _pump(
      tester,
      _GatedFoods()..error = const FoodSearchUnavailableException(),
    );

    await _search(tester, 'oats');
    await tester.pumpAndSettle();

    expect(find.byType(RemoteErrorView), findsOneWidget);
    expect(find.text('La búsqueda no está disponible'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-manual')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('manual-name')), findsOneWidget);
  });

  testWidgets('con la búsqueda caída «Reintentar» repite la búsqueda', (
    tester,
  ) async {
    final foods = _GatedFoods()..error = const FoodSearchUnavailableException();
    await _pump(tester, foods);

    await _search(tester, 'oats');
    await tester.pumpAndSettle();
    expect(find.byType(RemoteErrorView), findsOneWidget);

    foods
      ..error = null
      ..results = const [_oats];
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(find.byType(RemoteErrorView), findsNothing);
    expect(find.text('Oats'), findsOneWidget);
  });

  testWidgets('muestra la marca y el alimento elegido junto a la porción', (
    tester,
  ) async {
    const branded = FoodItem(
      fdcId: 2,
      name: 'OATS',
      baseServingG: 100,
      macros: Macros(kcal: 375, proteinG: 12.5, carbsG: 67.5, fatG: 6.25),
      brandOwner: 'The Moran Group Incorporated',
    );
    await _pump(tester, _GatedFoods()..results = const [_oats, branded]);

    await _search(tester, 'oats');
    await tester.pumpAndSettle();
    expect(find.text('The Moran Group Incorporated'), findsOneWidget);
    expect(find.byKey(const Key('food-selected')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('food-result-2')));
    await tester.pumpAndSettle();
    expect(find.text('Elegiste: OATS'), findsOneWidget);

    // Un término nuevo quita la selección y la porción.
    await _search(tester, 'oatmeal');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('food-selected')), findsNothing);
    expect(find.byKey(const Key('food-portion')), findsNothing);
  });

  testWidgets('cada resultado es un botón con estado de selección', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _GatedFoods()..results = const [_oats]);

    await _search(tester, 'oats');
    await tester.pumpAndSettle();

    final tile = find.byKey(const ValueKey('food-result-1'));
    expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
    var data = tester.getSemantics(tile).getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.flagsCollection.isSelected, Tristate.isFalse);
    expect(data.label, contains('Oats'));
    expect(data.hasAction(SemanticsAction.tap), isTrue);

    await tester.tap(tile);
    await tester.pumpAndSettle();

    data = tester.getSemantics(tile).getSemanticsData();
    expect(data.flagsCollection.isSelected, Tristate.isTrue);
    // La selección ya no se marca con «✓» dentro del nombre.
    expect(data.label, isNot(contains('✓')));
    expect(find.text('Oats'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('captura manual: enlaces del DS y teclado que avanza', (
    tester,
  ) async {
    await _pump(tester, _GatedFoods());

    expect(find.widgetWithText(TextLink, 'Captura manual'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextButton &&
            find
                .ancestor(
                  of: find.byWidget(widget),
                  matching: find.byType(TextLink),
                )
                .evaluate()
                .isEmpty,
      ),
      findsNothing,
    );
    await tester.tap(find.text('Captura manual'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(TextLink, 'Volver a la búsqueda'),
      findsOneWidget,
    );

    TextField field(String key) => tester.widget<TextField>(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(TextField),
      ),
    );
    for (final key in [
      'manual-name',
      'manual-portion',
      'manual-kcal',
      'manual-protein',
      'manual-carbs',
    ]) {
      expect(field(key).textInputAction, TextInputAction.next, reason: key);
    }
    expect(field('manual-fat').textInputAction, TextInputAction.done);
  });
}
