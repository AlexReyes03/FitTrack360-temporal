import 'package:fit_track_360/design_system/components/glass_dialog.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/exercise_instructions_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../design_system/ds_test_harness.dart';

/// QA-03: la hoja «Ver instrucciones» del tracker tiene título y un fondo
/// opaco del DS, así no se lee el contenido de atrás.
void main() {
  Future<void> open(WidgetTester tester, String? text) async {
    await tester.pumpWidget(
      dsLauncher(
        (context) => showExerciseInstructionsSheet(context, instructions: text),
      ),
    );
    await tester.tap(find.text('ABRIR'));
    await tester.pumpAndSettle();
  }

  testWidgets('tiene título de encabezado y fondo opaco bgMid', (tester) async {
    await open(tester, '  Baja controlado y empuja.  ');

    expect(find.text('Instrucciones'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Instrucciones')),
      matchesSemantics(label: 'Instrucciones', isHeader: true),
    );
    expect(find.text('Baja controlado y empuja.'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Baja controlado y empuja.')).style?.color,
      AppColors.textPrimary,
    );

    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.backgroundColor, AppColors.bgMid);
    expect(sheet.backgroundColor!.a, 1.0);
    final barriers = tester.widgetList<ModalBarrier>(find.byType(ModalBarrier));
    expect(barriers.map((b) => b.color), contains(glassBarrierColor));
  });

  testWidgets('sin instrucciones muestra el aviso del catálogo', (
    tester,
  ) async {
    await open(tester, '   ');

    expect(find.text('Instrucciones'), findsOneWidget);
    expect(
      find.text('Este ejercicio aún no tiene instrucciones en el catálogo.'),
      findsOneWidget,
    );
  });

  testWidgets('un texto largo se desplaza dentro de la hoja', (tester) async {
    await open(tester, List.filled(200, 'Mantén la espalda recta.').join(' '));

    expect(tester.takeException(), isNull);
    expect(
      find.ancestor(
        of: find.textContaining('Mantén la espalda recta.'),
        matching: find.byType(SingleChildScrollView),
      ),
      findsOneWidget,
    );
  });
}
