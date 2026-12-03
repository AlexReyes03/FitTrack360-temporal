import 'package:fit_track_360/features/workouts/presentation/tracker_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-05 (#285) y glosario (#254, #225): sin textos en inglés en el tracker.
/// La pantalla se llama «Entrenamiento en curso» (no «Tracker» ni «Sesión
/// activa») y el botón final dice «Finalizar entrenamiento».
void main() {
  testWidgets('el encabezado dice «Entrenamiento en curso», no «Tracker»', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: TrackerPage()));

    expect(find.text('Tracker'), findsNothing);
    expect(find.text('Sesión activa'), findsNothing);
    expect(find.text('Entrenamiento en curso'), findsOneWidget);
  });

  testWidgets('el botón final usa «Finalizar entrenamiento»', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TrackerPage()));

    expect(trackerFinishLabel, 'Finalizar entrenamiento');
    await tester.scrollUntilVisible(
      find.text('Finalizar entrenamiento'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Finalizar sesión'), findsNothing);
  });
}
