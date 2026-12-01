import 'package:fit_track_360/features/exercises/data/exercise.dart';
import 'package:fit_track_360/features/exercises/presentation/exercise_display_name.dart';
import 'package:fit_track_360/features/exercises/presentation/widgets/exercise_card.dart';
import 'package:fit_track_360/features/routines/data/routines_reader.dart';
import 'package:fit_track_360/features/routines/presentation/widgets/routine_exercise_tile.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/exercise_test_support.dart';

/// QA-05 (#285): el dataset trae los nombres en minúsculas; al mostrarlos se
/// pone la inicial en mayúscula sin modificar el dato guardado.
void main() {
  group('exerciseDisplayName', () {
    test('pone la inicial en mayúscula y conserva el resto', () {
      expect(exerciseDisplayName('barbell bench press'), 'Barbell bench press');
      expect(exerciseDisplayName('ñandú curl'), 'Ñandú curl');
      expect(exerciseDisplayName('ez barbell curl'), 'Ez barbell curl');
      expect(exerciseDisplayName('Press de banca'), 'Press de banca');
    });

    test('recorta espacios y no rompe con cifras ni texto vacío', () {
      expect(exerciseDisplayName('  sentadilla '), 'Sentadilla');
      expect(exerciseDisplayName('3/4 sit-up'), '3/4 sit-up');
      expect(exerciseDisplayName('   '), '');
    });

    test('exerciseTitle usa nameEs si existe y el nombre original si no', () {
      final translated = Exercise.fromJson(
        exerciseJson(name: 'air bike', nameEs: 'bicicleta en el aire'),
      );
      final original = Exercise.fromJson(exerciseJson(name: 'air bike'));
      expect(exerciseTitle(translated), 'Bicicleta en el aire');
      expect(exerciseTitle(original), 'Air bike');
    });
  });

  testWidgets('la tarjeta del catálogo muestra el nombre con mayúscula', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExerciseCard(
            exercise: Exercise.fromJson(
              exerciseJson(name: 'air bike', nameEs: 'bicicleta en el aire'),
            ),
            onTap: () {},
          ),
        ),
      ),
    );

    expect(find.text('Bicicleta en el aire'), findsOneWidget);
    expect(find.text('Air bike'), findsOneWidget);
    expect(find.text('bicicleta en el aire'), findsNothing);
  });

  testWidgets('el renglón de la rutina muestra el nombre con mayúscula', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RoutineExerciseTile(
            ordinal: 1,
            exercise: RoutineExerciseSummary(
              exerciseName: 'barbell squat',
              targetSets: 3,
              targetReps: 10,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Barbell squat'), findsOneWidget);
    expect(find.text('barbell squat'), findsNothing);
  });

  testWidgets('el tracker muestra el nombre con mayúscula', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TrackerPage(
          exercise: TrackerExerciseData(name: 'barbell squat', tags: []),
        ),
      ),
    );

    expect(find.text('Barbell squat'), findsOneWidget);
    expect(find.text('barbell squat'), findsNothing);
  });
}
