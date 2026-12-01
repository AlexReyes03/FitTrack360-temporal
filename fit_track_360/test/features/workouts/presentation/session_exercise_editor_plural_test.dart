import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/presentation/session_editor_view_model.dart';
import 'package:fit_track_360/features/workouts/presentation/session_exercise_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-01: el resumen del ejercicio usa «1 serie» y «2 series».
void main() {
  Future<void> pumpWith(WidgetTester tester, List<int> reps) async {
    final vm = SessionEditorViewModel(
      initial: WorkoutSessionDraft(
        startedAt: DateTime(2026, 11, 30, 8),
        exercises: [
          PlannedExercise(
            exerciseId: 'ej-a',
            exerciseName: 'Sentadilla',
            position: 0,
            targetSets: reps.length,
            targetReps: reps.first,
          ),
        ],
        sets: [
          for (final (index, value) in reps.indexed)
            PlannedSet(
              exerciseId: 'ej-a',
              order: index + 1,
              weightKg: 0,
              reps: value,
            ),
        ],
      ),
    );
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SessionExerciseEditor(viewModel: vm),
          ),
        ),
      ),
    );
  }

  testWidgets('una serie se escribe en singular', (tester) async {
    await pumpWith(tester, [5]);

    expect(find.text('1 serie × 5 reps'), findsOneWidget);
    expect(find.textContaining('1 series'), findsNothing);
  });

  testWidgets('dos series se escriben en plural', (tester) async {
    await pumpWith(tester, [5, 5]);

    expect(find.text('2 series × 5 reps'), findsOneWidget);
  });
}
