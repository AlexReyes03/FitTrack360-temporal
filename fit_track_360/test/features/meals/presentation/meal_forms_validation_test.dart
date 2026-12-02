import 'dart:async';

import 'package:fit_track_360/app/app.dart';
import 'package:fit_track_360/design_system/components/glass_bottom_sheet.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/photo_source_sheet.dart';
import 'package:fit_track_360/design_system/components/glass_dialog.dart';
import 'package:fit_track_360/design_system/components/primary_button.dart';
import 'package:fit_track_360/features/meals/domain/food_search_repository.dart';
import 'package:fit_track_360/features/meals/domain/macros.dart';
import 'package:fit_track_360/features/meals/domain/meal_entry.dart';
import 'package:fit_track_360/features/meals/domain/meal_item.dart';
import 'package:fit_track_360/features/meals/domain/meal_type.dart';
import 'package:fit_track_360/features/meals/presentation/food_search_page.dart';
import 'package:fit_track_360/features/meals/presentation/meal_item_form_page.dart';
import 'package:fit_track_360/features/meals/presentation/meals_page.dart';
import 'package:fit_track_360/features/meals/presentation/meals_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../settings/fakes.dart' show FakeConnectivityService;
import '../fakes.dart';

/// Pruebas de QA-02 (#282) y del pendiente de Comidas de UX-07 (#227):
/// errores por campo, macros coherentes, botón visible y «¿Descartar
/// cambios?» con el botón Volver y con el gesto del sistema.

const _arroz = MealItem(
  id: 'i1',
  name: 'Arroz',
  servingG: 150,
  macros: Macros(kcal: 195, proteinG: 4, carbsG: 42, fatG: 0.5),
);

Finder _field(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

/// Escribe en un campo aunque la lista lo haya dejado fuera de la vista.
Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.enterText(_field(key), text);
}

/// El error se pinta dentro del campo (`errorText` del `DsTextField`).
Finder _fieldError(String key, String message) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.text(message));

/// Pantalla de teléfono chico (390×640 lógicos) para revisar que el botón
/// de guardar no quede fuera de la vista.
void _setPhone(WidgetTester tester, {required bool small}) {
  tester.view.physicalSize = small
      ? const Size(1170, 1920)
      : const Size(1080, 2400);
  tester.view.devicePixelRatio = small ? 3 : 1;
  addTearDown(tester.view.reset);
}

void _expectFullyVisible(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(rect.bottom, lessThanOrEqualTo(screen.height));
}

const _ios = TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS});

/// Desliza desde el borde izquierdo, como el gesto de volver de iOS (QA-08).
/// Recorre el 80 % del ancho para que el gesto nativo complete la salida.
Future<void> _edgeSwipe(WidgetTester tester) async {
  final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  await tester.dragFrom(const Offset(5, 300), Offset(width * 0.8, 0));
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// Edición de un alimento
// ---------------------------------------------------------------------------

class _EditHost {
  final saved = <MealItem>[];
  MealMutationResult? popped;
  bool closed = false;
}

Future<_EditHost> _pumpEdit(WidgetTester tester, {bool small = false}) async {
  _setPhone(tester, small: small);
  final host = _EditHost();
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                host.popped = await Navigator.of(context)
                    .push<MealMutationResult>(
                      MaterialPageRoute(
                        builder: (_) => MealItemFormPage(
                          item: _arroz,
                          onSave: (item) async {
                            host.saved.add(item);
                            return MealMutationResult.success;
                          },
                        ),
                      ),
                    );
                host.closed = true;
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  expect(find.text('Editar alimento'), findsOneWidget);
  return host;
}

Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(PrimaryButton, 'Guardar cambios'));
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// Captura manual
// ---------------------------------------------------------------------------

class _SearchHost {
  final added = <NewMealEntry>[];
}

Future<_SearchHost> _pumpSearch(
  WidgetTester tester, {
  bool small = false,
}) async {
  _setPhone(tester, small: small);
  final host = _SearchHost();
  final foods = FakeFoodSearchRepository()
    ..error = const FoodSearchUnavailableException();
  final router = GoRouter(
    initialLocation: '/inicio',
    routes: [
      GoRoute(
        path: '/inicio',
        builder: (context, state) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                final entry = await context.push<NewMealEntry>('/buscar');
                if (entry != null) host.added.add(entry);
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/buscar',
        builder: (context, state) => FoodSearchPage(repository: foods),
      ),
      GoRoute(
        path: '/app/comidas',
        builder: (context, state) => const Text('comidas'),
      ),
    ],
  );
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Captura manual'));
  await tester.pumpAndSettle();
  return host;
}

Future<void> _fillManual(
  WidgetTester tester, {
  String name = 'Pan dulce',
  String? portion,
  String? kcal,
  String? protein,
  String? carbs,
  String? fat,
}) async {
  await _enter(tester, 'manual-name', name);
  if (portion != null) {
    await _enter(tester, 'manual-portion', portion);
  }
  if (kcal != null) await _enter(tester, 'manual-kcal', kcal);
  if (protein != null) {
    await _enter(tester, 'manual-protein', protein);
  }
  if (carbs != null) await _enter(tester, 'manual-carbs', carbs);
  if (fat != null) await _enter(tester, 'manual-fat', fat);
  await tester.pump();
}

Finder get _addButton =>
    find.widgetWithText(PrimaryButton, 'Agregar a Desayuno');

void main() {
  group('Editar alimento', () {
    testWidgets('«350-5» en calorías se rechaza con error en el campo', (
      tester,
    ) async {
      final host = await _pumpEdit(tester);

      await _enter(tester, 'edit-kcal', '350-5');
      await _tapSave(tester);

      expect(
        _fieldError(
          'edit-kcal',
          'Escribe un número válido, por ejemplo 150 o 12.5.',
        ),
        findsOneWidget,
      );
      expect(host.saved, isEmpty);
      expect(find.text('Editar alimento'), findsOneWidget);
    });

    testWidgets('macros que superan la porción marcan el macro mayor', (
      tester,
    ) async {
      final host = await _pumpEdit(tester);

      await _enter(tester, 'edit-carbs', '3000');
      await _tapSave(tester);

      expect(
        _fieldError(
          'edit-carbs',
          'Proteína, carbohidratos y grasa suman 3,004.5 g y la porción es '
              'de 150 g. Revisa los valores.',
        ),
        findsOneWidget,
      );
      expect(host.saved, isEmpty);
    });

    testWidgets('calorías incoherentes con los macros marcan las calorías', (
      tester,
    ) async {
      final host = await _pumpEdit(tester);

      await _enter(tester, 'edit-kcal', '20');
      await _tapSave(tester);

      expect(
        _fieldError(
          'edit-kcal',
          'Con esos macros serían unas 189 kcal. Revisa las calorías o los '
              'macros.',
        ),
        findsOneWidget,
      );
      expect(host.saved, isEmpty);

      // Al corregir el campo se guarda.
      await _enter(tester, 'edit-kcal', '195');
      await _tapSave(tester);
      expect(host.saved.single.macros.kcal, 195);
      expect(host.popped, MealMutationResult.success);
    });

    testWidgets('varios errores a la vez: cada uno en su campo', (
      tester,
    ) async {
      final host = await _pumpEdit(tester);

      await _enter(tester, 'edit-name', '');
      await _enter(tester, 'edit-portion', '');
      await _enter(tester, 'edit-fat', '-1');
      await _tapSave(tester);

      expect(
        _fieldError('edit-name', 'Escribe el nombre del alimento.'),
        findsOneWidget,
      );
      expect(
        _fieldError('edit-portion', 'Escribe la porción en gramos.'),
        findsOneWidget,
      );
      expect(
        _fieldError('edit-fat', 'Escribe un número mayor o igual a cero.'),
        findsOneWidget,
      );
      expect(host.saved, isEmpty);
    });

    testWidgets('con errores, «Guardar cambios» sigue a la vista', (
      tester,
    ) async {
      await _pumpEdit(tester, small: true);

      await _enter(tester, 'edit-name', '');
      await _enter(tester, 'edit-portion', 'abc');
      await _enter(tester, 'edit-kcal', '350-5');
      await _enter(tester, 'edit-protein', '-1');
      await _enter(tester, 'edit-carbs', 'x');
      await _enter(tester, 'edit-fat', 'y');
      await _tapSave(tester);

      _expectFullyVisible(
        tester,
        find.widgetWithText(PrimaryButton, 'Guardar cambios'),
      );
    });

    testWidgets('sin cambios, Volver sale sin preguntar', (tester) async {
      final host = await _pumpEdit(tester);

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar cambios?'), findsNothing);
      expect(host.closed, isTrue);
      expect(host.popped, isNull);
    });

    testWidgets('con cambios, Volver pregunta y «Seguir editando» se queda', (
      tester,
    ) async {
      final host = await _pumpEdit(tester);

      await _enter(tester, 'edit-name', 'Arroz rojo');
      await tester.pump();
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();

      expect(find.byType(GlassDialog), findsOneWidget);
      expect(find.text('¿Descartar cambios?'), findsOneWidget);

      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();

      expect(find.text('Editar alimento'), findsOneWidget);
      expect(find.text('Arroz rojo'), findsOneWidget);
      expect(host.closed, isFalse);

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Descartar'));
      await tester.pumpAndSettle();

      expect(host.closed, isTrue);
      expect(host.popped, isNull);
      expect(host.saved, isEmpty);
    });

    testWidgets('el gesto del sistema también pregunta', (tester) async {
      final host = await _pumpEdit(tester);

      await _enter(tester, 'edit-kcal', '200');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar cambios?'), findsOneWidget);
      expect(host.closed, isFalse);

      await tester.tap(find.widgetWithText(PrimaryButton, 'Descartar'));
      await tester.pumpAndSettle();
      expect(host.closed, isTrue);
      expect(host.saved, isEmpty);
    });

    testWidgets('sin cambios, el pop del sistema regresa sin preguntar', (
      tester,
    ) async {
      final host = await _pumpEdit(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar cambios?'), findsNothing);
      expect(host.closed, isTrue);
    });

    testWidgets('iOS: con cambios, el gesto de borde pregunta (QA-08)', (
      tester,
    ) async {
      final host = await _pumpEdit(tester);

      await _enter(tester, 'edit-name', 'Arroz rojo');
      await tester.pump();
      await _edgeSwipe(tester);

      expect(find.byType(GlassDialog), findsOneWidget);
      expect(find.text('¿Descartar cambios?'), findsOneWidget);
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(find.text('Editar alimento'), findsOneWidget);
      expect(host.closed, isFalse);

      await _edgeSwipe(tester);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Descartar'));
      await tester.pumpAndSettle();
      expect(host.closed, isTrue);
      expect(host.saved, isEmpty);
    }, variant: _ios);

    testWidgets('iOS: sin cambios, el gesto de borde regresa (QA-08)', (
      tester,
    ) async {
      final host = await _pumpEdit(tester);

      await _edgeSwipe(tester);

      expect(find.text('¿Descartar cambios?'), findsNothing);
      expect(host.closed, isTrue);
    }, variant: _ios);

    testWidgets('al guardar no pregunta por descartar', (tester) async {
      final host = await _pumpEdit(tester);

      await _enter(tester, 'edit-name', 'Arroz rojo');
      await _tapSave(tester);

      expect(find.text('¿Descartar cambios?'), findsNothing);
      expect(host.saved.single.name, 'Arroz rojo');
      expect(host.popped, MealMutationResult.success);
    });
  });

  group('Captura manual', () {
    testWidgets('caso QA: 100 g, 89 kcal y 3000 g de carbohidratos', (
      tester,
    ) async {
      final host = await _pumpSearch(tester);

      await _fillManual(tester, portion: '100', kcal: '89', carbs: '3000');
      await tester.tap(_addButton);
      await tester.pumpAndSettle();

      expect(
        _fieldError(
          'manual-carbs',
          'Proteína, carbohidratos y grasa suman 3,000 g y la porción es de '
              '100 g. Revisa los valores.',
        ),
        findsOneWidget,
      );
      expect(host.added, isEmpty);
      expect(find.byType(FoodSearchPage), findsOneWidget);
    });

    testWidgets('«350-5» y faltantes muestran el error en cada campo', (
      tester,
    ) async {
      final host = await _pumpSearch(tester);

      await _fillManual(tester, name: '', kcal: '350-5');
      await tester.tap(_addButton);
      await tester.pumpAndSettle();

      expect(
        _fieldError('manual-name', 'Escribe el nombre del alimento.'),
        findsOneWidget,
      );
      expect(
        _fieldError(
          'manual-kcal',
          'Escribe un número válido, por ejemplo 150 o 12.5.',
        ),
        findsOneWidget,
      );
      expect(host.added, isEmpty);
    });

    testWidgets('valores coherentes se agregan', (tester) async {
      final host = await _pumpSearch(tester);

      await _fillManual(
        tester,
        portion: '100',
        kcal: '389',
        protein: '16.9',
        carbs: '66,3',
        fat: '6.9',
      );
      await tester.tap(_addButton);
      await tester.pumpAndSettle();

      expect(host.added.single.name, 'Pan dulce');
      expect(host.added.single.macros.carbsG, 66.3);
      expect(find.text('¿Descartar cambios?'), findsNothing);
    });

    testWidgets('con errores, el botón de agregar sigue a la vista', (
      tester,
    ) async {
      await _pumpSearch(tester, small: true);

      await _fillManual(
        tester,
        name: '',
        portion: 'a',
        kcal: 'b',
        protein: '-1',
        carbs: 'c',
        fat: 'd',
      );
      await tester.tap(_addButton);
      await tester.pumpAndSettle();

      expect(
        _fieldError('manual-name', 'Escribe el nombre del alimento.'),
        findsOneWidget,
      );
      _expectFullyVisible(tester, _addButton);
    });

    testWidgets('sin capturar nada, Volver sale sin preguntar', (tester) async {
      await _pumpSearch(tester);

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar cambios?'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('con datos capturados, Volver pregunta antes de salir', (
      tester,
    ) async {
      final host = await _pumpSearch(tester);

      await _fillManual(tester, kcal: '120');
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar cambios?'), findsOneWidget);
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(find.byType(FoodSearchPage), findsOneWidget);
      expect(find.text('120'), findsOneWidget);

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Descartar'));
      await tester.pumpAndSettle();

      expect(find.byType(FoodSearchPage), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
      expect(host.added, isEmpty);
    });

    testWidgets('el gesto del sistema también pregunta', (tester) async {
      await _pumpSearch(tester);

      await _fillManual(tester, kcal: '120');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar cambios?'), findsOneWidget);
      expect(find.byType(FoodSearchPage), findsOneWidget);

      await tester.tap(find.widgetWithText(PrimaryButton, 'Descartar'));
      await tester.pumpAndSettle();
      expect(find.byType(FoodSearchPage), findsNothing);
    });

    testWidgets('sin capturar nada, el pop del sistema regresa', (
      tester,
    ) async {
      await _pumpSearch(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar cambios?'), findsNothing);
      expect(find.byType(FoodSearchPage), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets(
      'iOS: con datos capturados, el gesto de borde pregunta (QA-08)',
      (tester) async {
        final host = await _pumpSearch(tester);

        await _fillManual(tester, kcal: '120');
        await _edgeSwipe(tester);

        expect(find.byType(GlassDialog), findsOneWidget);
        expect(find.text('¿Descartar cambios?'), findsOneWidget);
        await tester.tap(find.text('Seguir editando'));
        await tester.pumpAndSettle();
        expect(find.byType(FoodSearchPage), findsOneWidget);
        expect(find.text('120'), findsOneWidget);

        await _edgeSwipe(tester);
        await tester.tap(find.widgetWithText(PrimaryButton, 'Descartar'));
        await tester.pumpAndSettle();
        expect(find.byType(FoodSearchPage), findsNothing);
        expect(find.text('abrir'), findsOneWidget);
        expect(host.added, isEmpty);
      },
      variant: _ios,
    );

    testWidgets('iOS: sin capturar nada, el gesto de borde regresa (QA-08)', (
      tester,
    ) async {
      await _pumpSearch(tester);

      await _edgeSwipe(tester);

      expect(find.text('¿Descartar cambios?'), findsNothing);
      expect(find.byType(FoodSearchPage), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    }, variant: _ios);
  });

  group('Comidas', () {
    Future<void> pumpMeals(
      WidgetTester tester,
      FakeMealsRepository meals,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/app/comidas',
        routes: [
          GoRoute(
            path: '/app/comidas',
            builder: (context, state) => MealsPage(
              mealsRepository: meals,
              foodsRepository: FakeFoodSearchRepository(),
              connectivityService: FakeConnectivityService(),
            ),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
    }

    testWidgets('el menú «⋮» de un alimento es una hoja glass', (tester) async {
      final meals = FakeMealsRepository()
        ..stored.add(
          MealEntry(
            id: 'm1',
            mealType: MealType.lunch,
            eatenAt: DateTime.now(),
            items: const [_arroz],
          ),
        );
      await pumpMeals(tester, meals);

      await tester.tap(find.byKey(const Key('item-menu-m1-0')));
      await tester.pumpAndSettle();

      expect(find.byType(PopupMenuItem<Object?>), findsNothing);
      expect(find.widgetWithText(GlassSheetAction, 'Editar'), findsOneWidget);
      final delete = tester.widget<GlassSheetAction>(
        find.widgetWithText(GlassSheetAction, 'Eliminar'),
      );
      expect(delete.destructive, isTrue);

      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(find.text('Editar alimento'), findsOneWidget);
    });

    testWidgets(
      'con el tema de la app, la hoja «⋮» se ve igual que las demás hojas glass',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final meals = FakeMealsRepository()
          ..stored.add(
            MealEntry(
              id: 'm1',
              mealType: MealType.lunch,
              eatenAt: DateTime.now(),
              items: const [_arroz],
            ),
          );
        await tester.pumpWidget(
          MaterialApp(
            theme: fitTrackDarkTheme,
            home: MealsPage(
              mealsRepository: meals,
              foodsRepository: FakeFoodSearchRepository(),
              connectivityService: FakeConnectivityService(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Material sheetMaterial() => tester.widget<Material>(
          find
              .descendant(
                of: find.byType(BottomSheet),
                matching: find.byType(Material),
              )
              .first,
        );

        await tester.tap(find.byKey(const Key('item-menu-m1-0')));
        await tester.pumpAndSettle();
        final menu = sheetMaterial();
        expect(menu.color, AppColors.bgMid);
        final shape = menu.shape as RoundedRectangleBorder?;
        expect(shape?.side.color, AppColors.glassBorder);
        expect(shape?.side.width, 1);
        expect(find.text('Arroz'), findsWidgets);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        // Referencia: la hoja «Cámara / Galería» de Progreso.
        final context = tester.element(find.byType(MealsPage));
        unawaited(showPhotoSourceSheet(context));
        await tester.pumpAndSettle();
        final photo = sheetMaterial();
        expect(menu.color, photo.color);
        expect(menu.shape, photo.shape);
        expect(menu.elevation, photo.elevation);
      },
    );

    testWidgets('los totales usan formato es-MX', (tester) async {
      final meals = FakeMealsRepository();
      await meals.add(
        NewMealEntry(
          mealType: MealType.dinner,
          eatenAt: DateTime.now(),
          name: 'Pizza familiar',
          portionG: 1200,
          macros: const Macros(
            kcal: 2150,
            proteinG: 95,
            carbsG: 260.5,
            fatG: 80,
          ),
        ),
      );
      await pumpMeals(tester, meals);

      expect(find.text('2,150 kcal'), findsOneWidget);
      expect(find.text('Cena · 2,150 kcal'), findsOneWidget);
      expect(find.textContaining('Pizza familiar · 1,200 g'), findsOneWidget);
      expect(
        find.textContaining('Carbohidratos\u00A0260.5\u00A0g'),
        findsOneWidget,
      );
    });
  });

  group('Nombre del alimento sin autocorrección (QA-02)', () {
    void expectNoAutocorrect(WidgetTester tester, String key) {
      final field = tester.widget<TextField>(_field(key));
      expect(field.autocorrect, isFalse, reason: '«Avena casera» → «camera»');
      expect(field.enableSuggestions, isFalse);
    }

    testWidgets('en captura manual', (tester) async {
      await _pumpSearch(tester);
      expectNoAutocorrect(tester, 'manual-name');
    });

    testWidgets('al editar un alimento', (tester) async {
      await _pumpEdit(tester);
      expectNoAutocorrect(tester, 'edit-name');
    });
  });
}
