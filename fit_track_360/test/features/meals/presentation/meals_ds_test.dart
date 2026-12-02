import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:fit_track_360/core/async_state.dart';
import 'package:fit_track_360/core/widgets/app_refresh_indicator.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/glass_bottom_sheet.dart';
import 'package:fit_track_360/design_system/components/glass_dialog.dart';
import 'package:fit_track_360/design_system/components/glass_surface.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/components/primary_button.dart';
import 'package:fit_track_360/design_system/tokens/app_spacing.dart';
import 'package:fit_track_360/features/meals/domain/macros.dart';
import 'package:fit_track_360/features/meals/domain/meal_entry.dart';
import 'package:fit_track_360/features/meals/domain/meal_item.dart';
import 'package:fit_track_360/features/meals/domain/meal_type.dart';
import 'package:fit_track_360/features/meals/presentation/meals_page.dart';
import 'package:fit_track_360/features/meals/presentation/meals_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../settings/fakes.dart' show FakeConnectivityService;
import '../fakes.dart';

/// Comidas en el design system (UX-01/02/03/06, retoma #245).

const _arroz = MealItem(
  id: 'i1',
  name: 'Arroz',
  servingG: 150,
  macros: Macros(kcal: 195, proteinG: 4, carbsG: 42, fatG: 0.5),
);

MealEntry _lunch({bool legacy = false}) => MealEntry(
  id: 'm1',
  mealType: MealType.lunch,
  eatenAt: DateTime.now(),
  // Un registro antiguo sin porción no se puede editar.
  items: legacy
      ? const [MealItem(name: 'Notas libres', servingG: 0, macros: Macros.zero)]
      : const [_arroz],
  isLegacy: legacy,
);

Future<void> _pump(
  WidgetTester tester,
  FakeMealsRepository meals, {
  FakeConnectivityService? connectivity,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MealsPage(
        mealsRepository: meals,
        foodsRepository: FakeFoodSearchRepository(),
        connectivityService: connectivity ?? FakeConnectivityService(),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('item-menu-m1-0')));
  await tester.pumpAndSettle();
}

Future<void> _pullToRefresh(WidgetTester tester) async {
  await tester.fling(find.byType(ListView), const Offset(0, 1000), 1000);
  await tester.pumpAndSettle();
}

void main() {
  group('MealsViewModel.refresh', () {
    test(
      'con datos no pasa por «cargando» y conserva el resumen si falla',
      () async {
        final meals = FakeMealsRepository()..stored.add(_lunch());
        final viewModel = MealsViewModel(meals);
        addTearDown(viewModel.dispose);
        await viewModel.load();
        expect(viewModel.state, isA<AsyncData>());

        final states = <Type>[];
        viewModel.addListener(() => states.add(viewModel.state.runtimeType));
        meals.listError = Exception('red');
        await viewModel.refresh();

        expect(
          states.where((type) => type.toString().contains('Loading')),
          isEmpty,
        );
        expect(viewModel.state, isA<AsyncData>());
        expect(viewModel.refreshError, isNotNull);

        meals.listError = null;
        await viewModel.refresh();
        expect(viewModel.refreshError, isNull);
        expect(viewModel.state, isA<AsyncData>());
      },
    );

    test('sin nada cargado equivale a load', () async {
      final meals = FakeMealsRepository()..listError = Exception('red');
      final viewModel = MealsViewModel(meals);
      addTearDown(viewModel.dispose);
      await viewModel.load();
      expect(viewModel.state, isA<AsyncError>());

      meals.listError = null;
      meals.stored.add(_lunch());
      await viewModel.refresh();

      expect(viewModel.state, isA<AsyncData>());
      expect(viewModel.refreshError, isNull);
    });
  });

  group('estados remotos y pull-to-refresh', () {
    testWidgets('mientras carga muestra la vista común de carga', (
      tester,
    ) async {
      final meals = FakeMealsRepository()..listGate = Completer<void>();
      await _pump(tester, meals, settle: false);
      await tester.pump();

      expect(find.byType(RemoteLoadingView), findsOneWidget);
      expect(find.text('Cargando comidas…'), findsOneWidget);

      meals.listGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RemoteEmptyView), findsOneWidget);
    });

    testWidgets('un error sin datos usa la vista común de error', (
      tester,
    ) async {
      final meals = FakeMealsRepository()..listError = Exception('red');
      await _pump(tester, meals);

      expect(find.byType(RemoteErrorView), findsOneWidget);
      expect(find.text('No se pudieron cargar tus comidas.'), findsOneWidget);
    });

    testWidgets('sin red muestra el banner offline común', (tester) async {
      await _pump(
        tester,
        FakeMealsRepository(),
        connectivity: FakeConnectivityService(online: false),
      );
      expect(find.text('Sin conexión'), findsOneWidget);
    });

    testWidgets('jalar para actualizar recarga y muestra lo nuevo', (
      tester,
    ) async {
      final meals = FakeMealsRepository();
      await _pump(tester, meals);
      expect(find.byType(AppRefreshIndicator), findsOneWidget);
      final calls = meals.listCalls;

      meals.stored.add(_lunch());
      await _pullToRefresh(tester);

      expect(meals.listCalls, calls + 1);
      expect(find.text('Comida · 195 kcal'), findsOneWidget);
    });

    testWidgets('si la recarga falla conserva el resumen y avisa encima', (
      tester,
    ) async {
      final meals = FakeMealsRepository()..stored.add(_lunch());
      await _pump(tester, meals);

      meals.listError = Exception('red');
      await _pullToRefresh(tester);

      expect(find.byKey(const Key('meals-refresh-error')), findsOneWidget);
      expect(find.text('No se pudo actualizar'), findsOneWidget);
      expect(find.text('Comida · 195 kcal'), findsOneWidget);

      meals.listError = null;
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('meals-refresh-error')),
          matching: find.text('Reintentar'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('meals-refresh-error')), findsNothing);
    });
  });

  group('componentes del DS', () {
    testWidgets('las tarjetas usan el padding común y la separación', (
      tester,
    ) async {
      final meals = FakeMealsRepository()..stored.add(_lunch());
      await _pump(tester, meals);

      final cards = tester.widgetList<GlassSurface>(
        find.ancestor(
          of: find.text('Comida · 195 kcal'),
          matching: find.byType(GlassSurface),
        ),
      );
      expect(
        cards.single.padding,
        const EdgeInsets.all(AppSpacing.cardPadding),
      );
      final summary = tester.widget<GlassSurface>(
        find.ancestor(
          of: find.byKey(const Key('daily-kcal')),
          matching: find.byType(GlassSurface),
        ),
      );
      expect(summary.padding, const EdgeInsets.all(AppSpacing.cardPadding));
    });

    testWidgets('eliminar confirma con el diálogo glass, no con AlertDialog', (
      tester,
    ) async {
      final meals = FakeMealsRepository()..stored.add(_lunch());
      await _pump(tester, meals);

      await _openMenu(tester);
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(find.byType(GlassDialog), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        tester
            .widget<PrimaryButton>(
              find.widgetWithText(PrimaryButton, 'Eliminar'),
            )
            .variant,
        PrimaryButtonVariant.destructive,
      );
    });

    testWidgets('el registro antiguo avisa con el diálogo glass', (
      tester,
    ) async {
      final meals = FakeMealsRepository()..stored.add(_lunch(legacy: true));
      await _pump(tester, meals);

      await _openMenu(tester);
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();

      expect(find.byType(GlassDialog), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Entendido'));
      await tester.pumpAndSettle();
      expect(find.byType(GlassDialog), findsNothing);
    });

    testWidgets('los avisos usan el snackbar del DS con su variante', (
      tester,
    ) async {
      final meals = FakeMealsRepository()..stored.add(_lunch());
      await _pump(tester, meals);

      await _openMenu(tester);
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      meals.deleteError = Exception('red');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('app-snack-bar-danger')),
        findsOneWidget,
      );
      expect(find.text('No se pudo eliminar el alimento.'), findsOneWidget);
    });

    testWidgets('el menú ⋮ mide 48 dp y se anuncia como botón (QA-11)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final meals = FakeMealsRepository()..stored.add(_lunch());
      await _pump(tester, meals);

      final menu = find.byKey(const Key('item-menu-m1-0'));
      final size = tester.getSize(menu);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      final data = tester.getSemantics(menu).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect('${data.label}${data.tooltip}', contains('Opciones de Arroz'));

      // La hoja de acciones es la glass del DS y sus opciones son botones.
      await _openMenu(tester);
      final actions = find.byType(GlassSheetAction);
      expect(actions, findsNWidgets(2));
      for (final element in actions.evaluate()) {
        final data = tester
            .getSemantics(find.byWidget(element.widget))
            .getSemanticsData();
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        expect(
          tester.getSize(find.byWidget(element.widget)).height,
          greaterThanOrEqualTo(48),
        );
      }
      handle.dispose();
    });

    testWidgets('el título de la pestaña es encabezado', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, FakeMealsRepository());

      final data = tester
          .getSemantics(find.text('Comidas de hoy'))
          .getSemanticsData();
      expect(data.flagsCollection.isHeader, isTrue);
      expect(data.flagsCollection.isSelected, Tristate.none);
      handle.dispose();
    });
  });

  group('Editar alimento', () {
    testWidgets('usa PageHeader y el botón muestra «Guardando…» sin spinner '
        'suelto', (tester) async {
      final meals = FakeMealsRepository()..stored.add(_lunch());
      await _pump(tester, meals);

      await _openMenu(tester);
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(PageHeader, 'Editar alimento'),
        findsOneWidget,
      );
      meals.updateGate = Completer<void>();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('edit-name')),
          matching: find.byType(TextField),
        ),
        'Arroz integral',
      );
      await tester.tap(find.text('Guardar cambios'));
      await tester.pump();

      final button = tester.widget<PrimaryButton>(find.byType(PrimaryButton));
      expect(button.isLoading, isTrue);
      expect(find.text('Guardando…'), findsOneWidget);
      // El único indicador es el del botón.
      expect(
        find.descendant(
          of: find.byType(PrimaryButton),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Un segundo toque no envía otra vez.
      await tester.tap(find.text('Guardando…'));
      await tester.pump();
      expect(meals.updates, hasLength(1));

      meals.updateGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Comida · 195 kcal'), findsOneWidget);
    });

    testWidgets('el teclado avanza entre campos y el último guarda', (
      tester,
    ) async {
      final meals = FakeMealsRepository()..stored.add(_lunch());
      await _pump(tester, meals);

      await _openMenu(tester);
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();

      TextField field(String key) => tester.widget<TextField>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(TextField),
        ),
      );
      for (final key in [
        'edit-name',
        'edit-portion',
        'edit-kcal',
        'edit-protein',
        'edit-carbs',
      ]) {
        expect(field(key).textInputAction, TextInputAction.next, reason: key);
      }
      expect(field('edit-fat').textInputAction, TextInputAction.done);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('edit-name')),
          matching: find.byType(TextField),
        ),
        'Arroz rojo',
      );
      await tester.showKeyboard(
        find.descendant(
          of: find.byKey(const Key('edit-fat')),
          matching: find.byType(TextField),
        ),
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(meals.updates.single.items.single.name, 'Arroz rojo');
    });
  });
}
