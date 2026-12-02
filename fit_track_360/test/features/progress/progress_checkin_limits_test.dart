import 'package:fit_track_360/features/progress/domain/body_weight_validation.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_checkin_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// AUD-08 / QA6 H-06: una cintura fuera de la cota del API se marca en el
/// campo y no se envía (antes llegaba un 400 y un error genérico).
void main() {
  Future<List<ProgressCheckInDraft>> pumpCard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final submitted = <ProgressCheckInDraft>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProgressCheckInCard(onSubmit: submitted.add),
          ),
        ),
      ),
    );
    return submitted;
  }

  Future<void> fill(WidgetTester tester, String key, String text) =>
      tester.enterText(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(EditableText),
        ),
        text,
      );

  testWidgets('cintura de 301 cm: error en el campo y no se envía', (
    tester,
  ) async {
    final submitted = await pumpCard(tester);
    await fill(tester, 'checkin-weight-field', '70');
    await fill(tester, 'checkin-waist-field', '301');
    await tester.tap(find.text('Guardar check-in'));
    await tester.pumpAndSettle();

    expect(find.text(kWaistInvalidError), findsOneWidget);
    expect(submitted, isEmpty);

    await fill(tester, 'checkin-waist-field', '300');
    await tester.tap(find.text('Guardar check-in'));
    await tester.pumpAndSettle();

    expect(find.text(kWaistInvalidError), findsNothing);
    expect(submitted.single.waistCm, 300);
  });

  testWidgets('grasa corporal de 101 %: error en el campo y no se envía', (
    tester,
  ) async {
    final submitted = await pumpCard(tester);
    await fill(tester, 'checkin-weight-field', '70');
    await fill(tester, 'checkin-body-fat-field', '101');
    await tester.tap(find.text('Guardar check-in'));
    await tester.pumpAndSettle();

    expect(find.text(kBodyFatInvalidError), findsOneWidget);
    expect(submitted, isEmpty);
  });
}
