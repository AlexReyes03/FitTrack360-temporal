import 'package:fit_track_360/design_system/tokens/tokens.dart';
import 'package:fit_track_360/design_system/widgets/ds_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<TextField> _pumpField(WidgetTester tester, {String? errorText}) async {
  final controller = TextEditingController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: DsTextField(
          controller: controller,
          label: 'Correo',
          errorText: errorText,
        ),
      ),
    ),
  );
  return tester.widget<TextField>(find.byType(TextField));
}

void main() {
  testWidgets('la etiqueta y el texto usan roles de AppTypography', (
    tester,
  ) async {
    final field = await _pumpField(tester);

    expect(field.style, AppTypography.input);
    expect(tester.widget<Text>(find.text('Correo')).style, AppTypography.label);
  });

  testWidgets('relleno y bordes usan AppColors y AppRadii.input', (
    tester,
  ) async {
    final field = await _pumpField(tester);
    final decoration = field.decoration!;

    expect(decoration.fillColor, AppColors.inputFill);
    final borders = {
      decoration.enabledBorder: AppColors.inputBorder,
      decoration.focusedBorder: AppColors.inputBorderFocused,
      decoration.disabledBorder: AppColors.inputBorderDisabled,
      decoration.errorBorder: AppColors.dangerBorder,
      decoration.focusedErrorBorder: AppColors.dangerBorder,
    };
    for (final entry in borders.entries) {
      final border = entry.key! as OutlineInputBorder;
      expect(border.borderRadius, BorderRadius.circular(AppRadii.input));
      expect(border.borderSide.color, entry.value);
    }
    expect(
      decoration.contentPadding,
      const EdgeInsets.symmetric(
        vertical: AppSpacing.sm,
        horizontal: AppSpacing.base,
      ),
    );
  });

  testWidgets('el mensaje de error usa AppTypography.fieldError', (
    tester,
  ) async {
    final field = await _pumpField(tester, errorText: 'Correo inválido');

    expect(field.decoration!.errorStyle, AppTypography.fieldError);
    expect(AppTypography.fieldError.color, AppColors.dangerText);
  });
}
