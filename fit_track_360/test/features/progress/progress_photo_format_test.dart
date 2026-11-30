import 'package:fit_track_360/features/progress/presentation/progress_photo_format.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_photo_comparison_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('fecha de las fotos (glosario #254: «30 nov 2026»)', () {
    test('día, mes abreviado en minúsculas y año', () {
      expect(formatPhotoDate(DateTime(2026, 11, 30)), '30 nov 2026');
      expect(formatPhotoDate(DateTime(2026, 3, 5)), '5 mar 2026');
      expect(formatPhotoDate(DateTime(2027, 1, 1, 23, 59)), '1 ene 2027');
    });
  });

  testWidgets('la tarjeta no promete «lado a lado» y usa la misma fecha', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(393, 852) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ProgressPhotoComparisonCard(
              status: ProgressSectionStatus.data,
              initialSlot: ProgressPhotoPreviewSlot(
                label: 'Inicial',
                dateLabel: formatPhotoDate(DateTime(2026, 11, 1)),
                weightLabel: '75.0 kg',
              ),
              currentSlot: ProgressPhotoPreviewSlot(
                label: 'Actual',
                dateLabel: formatPhotoDate(DateTime(2026, 11, 30)),
                weightLabel: '74.0 kg',
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.textContaining('lado a lado'), findsNothing);
    expect(find.text('Tu foto inicial y la más reciente'), findsOneWidget);
    expect(find.text('30 nov 2026'), findsOneWidget);
  });
}
