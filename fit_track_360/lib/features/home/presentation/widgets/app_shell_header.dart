import 'package:flutter/material.dart';

import '../../../../design_system/components/app_logo.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';

/// Header global del shell: logo de FitTrack360 y campana con badge de avisos
/// no leídos.
class AppShellHeader extends StatelessWidget {
  const AppShellHeader({
    super.key,
    required this.unreadCount,
    required this.onNotificationsTap,
  });

  final int unreadCount;
  final VoidCallback onNotificationsTap;

  @override
  Widget build(BuildContext context) {
    final hasUnread = unreadCount > 0;
    return Row(
      children: [
        const AppLogo(variant: AppLogoVariant.mark, height: 28),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            'FITTRACK360',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        // El `tooltip` del IconButton solo llega como «tooltip» al árbol de
        // accesibilidad y la campana no se anunciaba en iOS (#256): se
        // declara la etiqueta y el conteo de no leídas de forma explícita.
        Semantics(
          button: true,
          enabled: true,
          label: 'Notificaciones',
          value: hasUnread ? '$unreadCount sin leer' : null,
          onTap: onNotificationsTap,
          excludeSemantics: true,
          child: IconButton(
            tooltip: 'Notificaciones',
            onPressed: onNotificationsTap,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 42, height: 42),
            style: IconButton.styleFrom(
              // Visual de 42dp con area tactil de 48dp en cualquier plataforma
              // (el tema por defecto la compacta en escritorio y web).
              tapTargetSize: MaterialTapTargetSize.padded,
              backgroundColor: hasUnread
                  ? AppColors.glassFillStrong
                  : AppColors.glassFillSoft,
              side: BorderSide(
                color: hasUnread
                    ? AppColors.glassBorderStrong
                    : AppColors.glassBorder,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.option),
              ),
            ),
            icon: Badge.count(
              count: unreadCount,
              maxCount: 99,
              isLabelVisible: hasUnread,
              backgroundColor: AppColors.accentWhite,
              textColor: AppColors.textOnAccent,
              textStyle: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
              offset: const Offset(5, -5),
              child: Icon(
                hasUnread
                    ? Icons.notifications_rounded
                    : Icons.notifications_none_rounded,
                size: 22,
                color: hasUnread
                    ? AppColors.accentWhite
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
