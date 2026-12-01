import 'package:fit_track_360/features/workouts/data/workout_session.dart';
import 'package:fit_track_360/features/workouts/domain/workout_set.dart';
import 'package:fit_track_360/features/workouts/presentation/workouts_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

WorkoutSession _session(DateTime startedAt) => WorkoutSession(
  id: 's1',
  userId: 'u1',
  startedAt: startedAt,
  endedAt: startedAt.add(const Duration(minutes: 30)),
  notes: null,
  createdAt: startedAt,
  updatedAt: startedAt,
  sets: const [WorkoutSet(exerciseName: 'Sentadilla', weightKg: 60, reps: 8)],
);

Future<void> _pumpCard(
  WidgetTester tester,
  DateTime startedAt,
  DateTime now,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: WorkoutHistoryCard(
          session: _session(startedAt),
          now: now,
          onTap: () {},
        ),
      ),
    ),
  );
}

void main() {
  final now = DateTime(2026, 12, 1, 10);

  testWidgets(
    'QA-07: el historial usa la fecha relativa de Inicio («Hoy · 3:39»)',
    (tester) async {
      await _pumpCard(tester, DateTime(2026, 12, 1, 3, 39), now);
      expect(find.text('Hoy · 3:39'), findsOneWidget);
      expect(find.text('01/12/2026 03:39'), findsNothing);
    },
  );

  testWidgets('después de una semana muestra la fecha larga con hora', (
    tester,
  ) async {
    await _pumpCard(tester, DateTime(2026, 11, 4, 18, 5), now);
    expect(find.text('4 nov 2026 · 18:05'), findsOneWidget);
  });
}
