import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_range_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-05 (#285): los chips de rango usan el glosario de copy (#254):
/// «7 días», «30 días», «90 días», «1 año». Nada de «7d» ni «1y».
void main() {
  test('las etiquetas de rango siguen el glosario', () {
    expect(ProgressRange.values.map((range) => range.label).toList(), [
      '7 días',
      '30 días',
      '90 días',
      '1 año',
    ]);
  });

  for (final (name, width) in [
    ('iPhone SE', 320.0),
    ('iPhone 17 Pro', 402.0),
  ]) {
    testWidgets('caben sin desbordar en $name con texto al 130%', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 800),
              textScaler: const TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ProgressRangeSelector(
                  selected: ProgressRange.y1,
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      for (final label in ['7 días', '30 días', '90 días', '1 año']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('1y'), findsNothing);
    });
  }
}
