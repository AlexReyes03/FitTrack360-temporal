import 'package:fit_track_360/app/app.dart';
import 'package:fit_track_360/design_system/widgets/ds_text_field.dart';
import 'package:fit_track_360/features/workouts/domain/workout_limits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(
  locale: fitTrackLocale,
  supportedLocales: fitTrackSupportedLocales,
  localizationsDelegates: fitTrackLocalizationsDelegates,
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(16), child: child),
  ),
);

/// QA-16 (resto de H-07): el contador visible de las notas lleva separador de
/// miles, como el resto de la app (glosario §3).
void main() {
  testWidgets('el contador de notas dice «0/1,000» y luego «12/1,000»', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _host(
        DsTextField(
          controller: controller,
          label: 'Notas',
          maxLength: WorkoutLimits.maxNotesLength,
        ),
      ),
    );

    expect(find.text('0/1,000'), findsOneWidget);
    expect(find.text('0/1000'), findsNothing);

    await tester.enterText(find.byType(TextField), 'En ayunas ok');
    await tester.pump();
    expect(find.text('12/1,000'), findsOneWidget);
  });

  testWidgets('el lector de pantalla oye cuántos caracteres quedan', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        DsTextField(
          controller: TextEditingController(),
          label: 'Notas',
          maxLength: WorkoutLimits.maxNotesLength,
        ),
      ),
    );

    expect(find.bySemanticsLabel('Quedan 1,000 caracteres'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('sin maxLength no hay contador', (tester) async {
    await tester.pumpWidget(
      _host(DsTextField(controller: TextEditingController(), label: 'Nombre')),
    );
    expect(find.textContaining('/'), findsNothing);
  });
}
