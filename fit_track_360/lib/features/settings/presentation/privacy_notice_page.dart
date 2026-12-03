import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/components/status_banner.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../data/privacy_api_repository.dart';
import '../domain/privacy_notice.dart';
import '../domain/privacy_repository.dart';
import 'privacy_notice_view_model.dart';

/// Tarjeta de contenido con el padding común (#221).
const EdgeInsets _cardPadding = EdgeInsets.all(AppSpacing.cardPadding);

/// Texto de apoyo en `textSecondary` (≥ 4.5:1 sobre las tarjetas glass).
final TextStyle _secondary = AppTypography.body.copyWith(
  color: AppColors.textSecondary,
);

/// Aviso de privacidad (UX-11): versión vigente, secciones y consentimiento.
/// Ruta pública (`/aviso-privacidad`) y también se abre desde Perfil.
class PrivacyNoticePage extends StatefulWidget {
  const PrivacyNoticePage({
    super.key,
    this.userId,
    this.repository,
    this.connectivityService,
  });

  /// Usuario que registra el consentimiento. Sin él, la página es solo lectura.
  final String? userId;
  final PrivacyRepository? repository;

  /// Fuente del banner sin conexión; por defecto la del dispositivo.
  final ConnectivityService? connectivityService;

  @override
  State<PrivacyNoticePage> createState() => _PrivacyNoticePageState();
}

class _PrivacyNoticePageState extends State<PrivacyNoticePage> {
  ApiClient? _ownedClient;
  late final PrivacyNoticeViewModel _vm = PrivacyNoticeViewModel(
    widget.repository ?? PrivacyApiRepository(_ownedClient = ApiClient()),
    userId: widget.userId,
  );
  bool _acceptedNotice = false;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onChange);
    _vm.load();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    _vm.dispose();
    _ownedClient?.dispose();
    super.dispose();
  }

  /// Sin pantalla debajo (enlace directo) «Volver» lleva al inicio; sin
  /// sesión, el router redirige a `/login`.
  void _backFallback() => GoRouter.maybeOf(context)?.go('/app');

  /// El banner sin conexión solo recarga si el aviso aún no se tiene.
  void _retryFromBanner() {
    if (_vm.notice == null) _vm.load();
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffoldTemplate(
      // #284: mismo encabezado que el resto de las subpantallas.
      header: PageHeader(
        title: 'Aviso de privacidad',
        onBackFallback: _backFallback,
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.contentMaxWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OfflineBanner(
                  service: widget.connectivityService,
                  onRetry: _retryFromBanner,
                ),
                Expanded(
                  child: _vm.state.when(
                    loading: () => _stateList(
                      const RemoteLoadingView(
                        message: 'Cargando el aviso de privacidad…',
                      ),
                    ),
                    error: (error, _) => _stateList(
                      error is SessionExpiredException
                          ? RemoteErrorView(
                              key: const Key('privacy-load-login'),
                              title: 'Sesión expirada',
                              message: privacySessionExpiredMessage,
                              retryLabel: 'Iniciar sesión',
                              icon: Icons.lock_outline_rounded,
                              onRetry: () => context.go('/login'),
                            )
                          : RemoteErrorView(
                              key: const Key('privacy-error'),
                              title: _vm.error ?? privacyUnavailableMessage,
                              message:
                                  'Revisa tu conexión e inténtalo de nuevo.',
                              onRetry: _vm.load,
                            ),
                    ),
                    empty: () => _stateList(
                      RemoteEmptyView(
                        title: 'El aviso no tiene secciones para mostrar.',
                        message: 'Intenta cargarlo de nuevo.',
                        icon: Icons.privacy_tip_outlined,
                        actionLabel: 'Reintentar',
                        onAction: _vm.load,
                      ),
                    ),
                    data: _content,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Carga, error y vacío van en una lista para no desbordar con letra grande.
  Widget _stateList(Widget child) => ListView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.base,
      AppSpacing.md,
      AppSpacing.lg,
    ),
    children: [child],
  );

  Widget _content(PrivacyNotice notice) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.base,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        GlassSurface(
          padding: _cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Versión ${notice.version} · '
                '${formatPrivacyNoticeDate(notice.date)}',
                key: const Key('privacy-version'),
                // textSecondary: textMuted no llega a 4.5:1 sobre el brillo
                // del fondo (#226).
                style: AppTypography.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              for (final (index, section) in notice.sections.indexed) ...[
                const SizedBox(height: AppSpacing.base),
                Semantics(
                  header: true,
                  child: Text(
                    section.title,
                    key: Key('privacy-section-title-$index'),
                    style: AppTypography.sectionTitle,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  section.text,
                  style: AppTypography.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              if (!notice.includesMedicalLimit) ...[
                const SizedBox(height: AppSpacing.base),
                const StatusBanner(
                  key: Key('privacy-medical-missing'),
                  variant: StatusBannerVariant.warning,
                  message: 'El aviso recibido no incluye una sección de salud.',
                ),
              ],
            ],
          ),
        ),
        if (_vm.canRegisterConsent) ...[
          const SizedBox(height: AppSpacing.sectionGap),
          _consent(),
        ],
      ],
    );
  }

  Widget _consent() {
    return GlassSurface(
      padding: _cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: const Text(
              'Consentimiento',
              style: AppTypography.sectionTitle,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (_vm.alreadyAccepted)
            Text(
              _vm.acceptedAt == null
                  ? 'Ya aceptaste esta versión del aviso.'
                  : 'Aceptaste esta versión del aviso el '
                        '${formatPrivacyNoticeDate(_vm.acceptedAt!.toLocal())}.',
              key: const Key('privacy-consent-current'),
              style: _secondary,
            )
          else if (!_vm.versionSupported)
            const StatusBanner(
              key: Key('privacy-version-warning'),
              variant: StatusBannerVariant.warning,
              message: privacyConsentVersionMessage,
            )
          else if (_vm.receipt != null)
            StatusBanner(
              key: const Key('privacy-consent-confirmation'),
              variant: StatusBannerVariant.success,
              message:
                  'Consentimiento registrado para la versión '
                  '${_vm.receipt!.version}.',
            )
          else ...[
            Text(
              'Al aceptar se registrará tu consentimiento en el servidor para '
              'la versión vigente del aviso.',
              style: _secondary,
            ),
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                key: const Key('privacy-consent-checkbox'),
                value: _acceptedNotice,
                onChanged: _vm.submitting
                    ? null
                    : (value) =>
                          setState(() => _acceptedNotice = value ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: AppColors.accentWhite,
                checkColor: AppColors.textOnAccent,
                title: const Text(
                  'He leído y acepto el aviso de privacidad.',
                  style: AppTypography.body,
                ),
              ),
            ),
            PrimaryButton(
              label: _vm.submitting ? 'Registrando…' : 'Aceptar aviso',
              onPressed: _vm.canAcceptConsent && _acceptedNotice
                  ? _vm.acceptConsent
                  : null,
            ),
          ],
          if (_vm.error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            StatusBanner(
              key: const Key('privacy-consent-error'),
              variant: StatusBannerVariant.danger,
              message: _vm.error!,
              action: _vm.error == privacySessionExpiredMessage
                  ? SecondaryButton(
                      key: const Key('privacy-login'),
                      label: 'Iniciar sesión',
                      expand: true,
                      onPressed: () => context.go('/login'),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}
