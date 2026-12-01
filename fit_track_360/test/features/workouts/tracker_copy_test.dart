import 'package:fit_track_360/features/workouts/presentation/tracker_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-05 (#285): sin textos en inglés en el tracker. El glosario (#254) usa
/// «Entrenamiento en curso» en lugar de «Tracker»; el chip usa la forma corta.
void main() {
  testWidgets('el chip del encabezado dice «En curso», no «Tracker»', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: TrackerPage()));

    expect(find.text('Tracker'), findsNothing);
    expect(find.text('En curso'), findsOneWidget);
  });
}
