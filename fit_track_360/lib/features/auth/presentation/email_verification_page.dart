import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../design_system/components/app_snack_bar.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/components/status_banner.dart';
import '../../../design_system/templates/form_page_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/components/text_link.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../notifications/presentation/notifications_scope.dart';
import '../../notifications/presentation/push_notifications_scope.dart';
import '../domain/auth_messages.dart';
import '../domain/email_verification.dart';
import 'email_verification_view_model.dart';
import 'widgets/auth_status_banner.dart';

/// «Verifica tu correo» (AUD-02). Se llega desde el registro con correo y
/// contraseña o desde un inicio de sesión con el correo sin verificar.
class EmailVerificationPage extends StatefulWidget {
  const EmailVerificationPage({
    super.key,
    this.emailJustSent = false,
    this.repository,
    this.resendCooldown = emailVerificationResendCooldown,
    this.sendLog,
  });

  /// El correo se acaba de enviar (registro): el reenvío arranca con espera.
  final bool emailJustSent;
  final EmailVerificationRepository? repository;
  final Duration resendCooldown;

  /// Hora del último envío; por defecto el almacenamiento seguro (QA-11).
  final VerificationEmailSendLog? sendLog;

  @override
  State<EmailVerificationPage> createState() => _EmailVerificationPageState();
}

class _EmailVerificationPageState extends State<EmailVerificationPage> {
  late final EmailVerificationViewModel _viewModel = EmailVerificationViewModel(
    repository: widget.repository,
    emailJustSent: widget.emailJustSent,
    resendCooldown: widget.resendCooldown,
    sendLog: widget.sendLog,
  );
  final GlobalKey _bannerKey = GlobalKey();
  String? _lastError;

  @override
  void initState() {
    super.initState();
    _viewModel.addListener(_onViewModelChanged);
  }

  @override
  void dispose() {
    _viewModel
      ..removeListener(_onViewModelChanged)
      ..dispose();
    super.dispose();
  }

  void _onViewModelChanged() {
    if (!mounted) return;
    final error = _viewModel.errorMessage;
    if (error != null && error != _lastError) revealAuthBanner(_bannerKey);
    _lastError = error;
    setState(() {});
  }

  Future<void> _confirm() async {
    final ok = await _viewModel.confirmVerified();
    if (!ok || !mounted) return;
    NotificationsScope.maybeOf(context)?.clearOnLogout();
    context.go(PushNotificationsScope.takePendingRouteOr(context, '/app'));
  }

  Future<void> _resend() async {
    final ok = await _viewModel.resend();
    if (!ok || !mounted) return;
    showAppSnackBar(
      context,
      message: AuthMessages.verifyEmailResent,
      variant: StatusBannerVariant.success,
    );
  }

  Future<void> _useAnotherAccount() async {
    await _viewModel.useAnotherAccount();
    if (!mounted || !_viewModel.signedOut) return;
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final vm = _viewModel;
    final error = vm.errorMessage;
    final seconds = vm.resendSecondsLeft;
    return FormPageTemplate(
      header: const PageHeader(
        title: AuthMessages.verifyEmailTitle,
        subtitle: AuthMessages.verifyEmailSubtitle,
        showBack: false,
      ),
      fields: GlassSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ExcludeSemantics(
              child: Icon(
                Icons.mark_email_unread_outlined,
                size: 40,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              vm.instructions,
              key: const Key('verify-email-instructions'),
              textAlign: TextAlign.center,
              style: AppTypography.body,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              AuthMessages.verifyEmailSpamHint,
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(
              label: AuthMessages.verifyEmailConfirm,
              loadingLabel: AuthMessages.verifyEmailConfirming,
              isLoading: vm.isChecking,
              onPressed: vm.isResending || vm.isLeaving ? null : _confirm,
            ),
            if (error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              AuthStatusBanner(key: _bannerKey, message: error),
            ],
            const SizedBox(height: AppSpacing.sm),
            SecondaryButton(
              key: const Key('verify-email-resend'),
              label: seconds > 0
                  ? AuthMessages.verifyEmailResendIn(seconds)
                  : AuthMessages.verifyEmailResend,
              icon: Icons.refresh_rounded,
              expand: true,
              isLoading: vm.isResending,
              onPressed: vm.canResend ? _resend : null,
            ),
            const SizedBox(height: AppSpacing.xs),
            Align(
              child: TextLink(
                label: AuthMessages.verifyEmailUseAnother,
                onPressed: vm.isBusy ? null : _useAnotherAccount,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
