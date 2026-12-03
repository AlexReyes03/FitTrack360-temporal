import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/design_system/widgets/app_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('las tres viñetas del fondo usan tokens backdropGlow*', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: AppBackground(child: Text('contenido'))),
    );

    final painters = tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(AppBackground),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((paint) => paint.painter)
        .whereType<CustomPainter>();
    // El painter es privado; se lee su color sin exponerlo en la API.
    final colors = painters.map((p) => (p as dynamic).color as Color).toList();

    expect(colors, [
      AppColors.backdropGlowStrong,
      AppColors.backdropGlowSilver,
      AppColors.backdropGlowSoft,
    ]);
    expect(find.text('contenido'), findsOneWidget);
  });
}
