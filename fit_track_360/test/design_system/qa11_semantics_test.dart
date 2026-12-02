import 'package:fit_track_360/design_system/components/glass_bottom_sheet.dart';
import 'package:fit_track_360/features/exercises/presentation/widgets/exercise_filters.dart';
import 'package:fit_track_360/features/meals/presentation/food_search_page.dart';
import 'package:fit_track_360/features/settings/presentation/widgets/profile_controls.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/tracker_controls.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/workout_dialogs.dart';
import 'package:flutter/material.dart';

import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/meals/fakes.dart';

/// QA-11 (H-16): observaciones de accesibilidad de la QA6 (`ax` en iOS).
Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: Center(child: child)),
  ),
);

SemanticsData _data(WidgetTester tester, Finder finder) =>
    tester.getSemantics(finder).getSemanticsData();

void main() {
  testWidgets('los botones de icono del tracker no repiten su etiqueta', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TrackerIconControl(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Volver',
            onPressed: () {},
          ),
          TrackerIconControl(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Eliminar serie',
            destructive: true,
            onPressed: () {},
          ),
        ],
      ),
    );

    for (final label in ['Volver', 'Eliminar serie']) {
      final data = _data(tester, find.bySemanticsLabel(label));
      expect(data.label, label);
      // iOS concatena label y tooltip: «Volver | Volver».
      expect(data.tooltip, isEmpty, reason: label);
      expect(data.flagsCollection.isButton, isTrue);
    }
    handle.dispose();
  });

  testWidgets('«Seguir editando» es un nodo propio en el diálogo', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDiscardChangesDialog(context),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    final data = _data(tester, find.bySemanticsLabel('Seguir editando'));
    expect(data.label, 'Seguir editando');
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('el selector kg/lb expone cuál está seleccionado', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      ProfileSegmentedSelector<String>(
        label: 'Peso',
        values: const ['kg', 'lb'],
        selected: 'kg',
        labelOf: (value) => value,
        onSelected: (_) {},
      ),
    );

    final kg = _data(tester, find.bySemanticsLabel('kg'));
    final lb = _data(tester, find.bySemanticsLabel('lb'));
    expect(kg.flagsCollection.isSelected, Tristate.isTrue);
    expect(lb.flagsCollection.isSelected, Tristate.isFalse);
    expect(kg.flagsCollection.isButton, isTrue);
    expect(lb.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('el tipo de comida expone cuál está seleccionado', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(home: FoodSearchPage(repository: FakeFoodSearchRepository())),
    );
    await tester.pumpAndSettle();

    final chips = find.byType(ChoiceChip);
    expect(chips, findsWidgets);
    var selected = 0;
    for (final element in chips.evaluate()) {
      final data = tester
          .getSemantics(find.byWidget(element.widget))
          .getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isSelected, isNot(Tristate.none));
      if (data.flagsCollection.isSelected == Tristate.isTrue) selected++;
    }
    expect(selected, 1);
    handle.dispose();
  });

  testWidgets('los tres filtros de Ejercicios se distinguen al leerlos', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      SingleChildScrollView(
        child: ExerciseFilters(
          bodyPart: null,
          equipment: null,
          target: null,
          onBodyPartChanged: (_) {},
          onEquipmentChanged: (_) {},
          onTargetChanged: (_) {},
        ),
      ),
    );

    for (final label in ['Zona del cuerpo', 'Equipo', 'Músculo objetivo']) {
      final data = _data(tester, find.bySemanticsLabel(RegExp('^$label')));
      expect(data.label, contains('Todos'), reason: label);
      expect(data.hasAction(SemanticsAction.tap), isTrue, reason: label);
    }
    handle.dispose();
  });

  testWidgets('las opciones de las hojas glass se anuncian como botones', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassSheetAction(label: 'Cámara', onTap: () {}),
          GlassSheetAction(label: 'Galería', onTap: () {}),
          GlassSheetAction(label: 'Editar', onTap: () {}),
          GlassSheetAction(label: 'Eliminar', destructive: true, onTap: () {}),
        ],
      ),
    );

    for (final label in ['Cámara', 'Galería', 'Editar', 'Eliminar']) {
      final data = _data(tester, find.bySemanticsLabel(label));
      expect(data.label, label);
      expect(data.flagsCollection.isButton, isTrue, reason: label);
      expect(data.hasAction(SemanticsAction.tap), isTrue, reason: label);
    }
    handle.dispose();
  });
}
