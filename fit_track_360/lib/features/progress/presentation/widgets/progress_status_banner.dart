import 'package:flutter/material.dart';

import '../../../../design_system/components/status_banner.dart';
import '../state/progress_view_state.dart';

/// Aviso de resultado de Progreso (éxito, aviso o error) sobre el
/// [StatusBanner] del DS: traduce [ProgressFeedbackTone] a su variante y
/// conserva la clave `progress-feedback-<tono>` para las pruebas. Es una live
/// region, así que los lectores de pantalla lo anuncian al aparecer.
class ProgressStatusBanner extends StatelessWidget {
  const ProgressStatusBanner({
    super.key,
    required this.message,
    required this.tone,
    this.title,
  });

  final String message;
  final ProgressFeedbackTone tone;
  final String? title;

  static StatusBannerVariant variantOf(ProgressFeedbackTone tone) {
    return switch (tone) {
      ProgressFeedbackTone.success => StatusBannerVariant.success,
      ProgressFeedbackTone.warning => StatusBannerVariant.warning,
      ProgressFeedbackTone.error => StatusBannerVariant.danger,
    };
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: Key('progress-feedback-${tone.name}'),
      child: StatusBanner(
        variant: variantOf(tone),
        title: title,
        message: message,
      ),
    );
  }
}
