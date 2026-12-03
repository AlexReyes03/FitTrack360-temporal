import 'package:flutter/material.dart';

import '../../../../design_system/components/text_link.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_typography.dart';

/// Pregunta + enlace centrados, p. ej. «¿Ya tienes una cuenta? Inicia sesión».
class AuthLinkRow extends StatelessWidget {
  final String prompt;
  final String label;
  final VoidCallback? onPressed;

  const AuthLinkRow({
    super.key,
    required this.prompt,
    required this.label,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          prompt,
          style: AppTypography.body.copyWith(color: AppColors.textSecondary),
        ),
        TextLink(label: label, onPressed: onPressed),
      ],
    );
  }
}
