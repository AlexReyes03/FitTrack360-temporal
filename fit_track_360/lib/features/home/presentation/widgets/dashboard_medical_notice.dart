import 'package:flutter/material.dart';

import '../../../../design_system/components/status_banner.dart';

/// Aviso médico permanente de Inicio: `StatusBanner` Warning del DS.
///
/// `liveRegion: false` porque es un aviso fijo, no un cambio de estado que
/// el lector de pantalla deba anunciar al aparecer.
class DashboardMedicalNotice extends StatelessWidget {
  const DashboardMedicalNotice({super.key});

  static const message =
      'Aviso médico: FitTrack360 es una herramienta de registro. No ofrece '
      'diagnósticos ni sustituye la atención médica o nutricional.';

  @override
  Widget build(BuildContext context) {
    return const StatusBanner(
      variant: StatusBannerVariant.warning,
      icon: Icons.health_and_safety_outlined,
      message: message,
      liveRegion: false,
    );
  }
}
