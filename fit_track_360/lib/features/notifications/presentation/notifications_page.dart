import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/components/app_snack_bar.dart';
import '../../../design_system/components/glass_dialog.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_radii.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../domain/app_notification.dart';
import '../domain/push_deep_link.dart';
import 'notifications_scope.dart';
import 'notifications_view_model.dart';
import 'open_internal_route.dart';

/// Centro de notificaciones en estilo Liquid Glass.
///
/// Usa [NotificationsScope] por defecto y permite inyectar [viewModel] en
/// pruebas sin tocar el contrato de estado ni el router.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    super.key,
    this.viewModel,
    this.connectivityService,
  });

  /// Inyectable en pruebas; por defecto se toma del scope global.
  final NotificationsViewModel? viewModel;

  /// Fuente de conectividad del banner offline; inyectable en pruebas.
  final ConnectivityService? connectivityService;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  NotificationsViewModel? _viewModel;
  bool _ownsViewModel = false;
  bool _didTriggerInitialLoad = false;
  bool _showingMutationError = false;
  bool _showingConfirmation = false;
  final Set<String> _pendingDismissIds = <String>{};

  @override
  void initState() {
    super.initState();
    final injected = widget.viewModel;
    if (injected != null) {
      _attachViewModel(injected);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_viewModel == null) {
      final scope = NotificationsScope.maybeOf(context);
      if (scope != null) {
        _attachViewModel(scope);
      } else {
        _ownsViewModel = true;
        _attachViewModel(NotificationsViewModel());
      }
    }
    final viewModel = _viewModel;
    if (viewModel != null &&
        !_didTriggerInitialLoad &&
        (!viewModel.hasLoaded || viewModel.sessionExpired)) {
      _didTriggerInitialLoad = true;
      scheduleMicrotask(() {
        if (!mounted) return;
        if (viewModel.sessionExpired) {
          viewModel.clearOnLogout();
        }
        unawaited(viewModel.load());
      });
    }
    _handleViewModelChanged();
  }

  @override
  void dispose() {
    _viewModel?.removeListener(_handleViewModelChanged);
    if (_ownsViewModel) _viewModel?.dispose();
    super.dispose();
  }

  void _attachViewModel(NotificationsViewModel viewModel) {
    if (identical(_viewModel, viewModel)) return;
    _viewModel?.removeListener(_handleViewModelChanged);
    _viewModel = viewModel;
    viewModel.addListener(_handleViewModelChanged);
  }

  void _handleViewModelChanged() {
    final viewModel = _viewModel;
    if (viewModel == null || !mounted) return;
    final error = viewModel.mutationError;
    if (error != null && !_showingMutationError) {
      _showingMutationError = true;
      scheduleMicrotask(() {
        if (!mounted) return;
        viewModel.clearMutationError();
        _showingMutationError = false;
        _showSnackBar(error);
      });
    }
    final confirmation = viewModel.confirmationMessage;
    if (confirmation != null && !_showingConfirmation) {
      _showingConfirmation = true;
      scheduleMicrotask(() {
        if (!mounted) return;
        viewModel.clearConfirmationMessage();
        _showingConfirmation = false;
        _showSnackBar(confirmation);
      });
    }
  }

  void _showSnackBar(String message) {
    showAppSnackBar(context, message: message);
  }

  void _showUndoSnackBar(NotificationsViewModel viewModel, String id) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      unawaited(viewModel.confirmRemove(id));
      return;
    }
    messenger.hideCurrentSnackBar();
    final controller = messenger.showSnackBar(
      SnackBar(
        content: const Text(
          notificationDeletedMessage,
          style: TextStyle(color: AppColors.textPrimary),
        ),
        backgroundColor: AppColors.bgMid,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        persist: false,
        action: SnackBarAction(
          label: 'Deshacer',
          textColor: AppColors.textPrimary,
          onPressed: () => viewModel.undoRemove(id),
        ),
      ),
    );
    // Se usa el ViewModel capturado: si la pantalla ya se cerró, el aviso
    // sigue en el ScaffoldMessenger raíz y el borrado debe completarse.
    unawaited(
      controller.closed.then((reason) {
        if (reason != SnackBarClosedReason.action) {
          unawaited(viewModel.confirmRemove(id));
        }
      }),
    );
  }

  /// Tocar la tarjeta solo marca como leída y abre su destino, si lo tiene.
  Future<void> _openNotification(String id) async {
    final viewModel = _viewModel;
    if (viewModel == null) return;
    // Misma whitelist que el push: un targetRoute desconocido no navega.
    final route = resolveInternalRoute(await viewModel.openNotification(id));
    if (!mounted || route == null) return;
    // QA-09: las pestañas del shell se abren con `go`; apilarlas reventaba
    // la navegación con llaves de página duplicadas.
    openInternalRoute(context, route);
  }

  /// UX-07: deslizar oculta la notificación y ofrece «Deshacer». El borrado
  /// remoto solo ocurre cuando el aviso se cierra sin deshacer (expira, se
  /// descarta o lo reemplaza otro). [_pendingDismissIds] permite desmontar el
  /// [Dismissible] en el frame actual aunque la notificación regrese a la
  /// lista en el mismo microtask.
  void _onDismissNotification(String id) {
    final viewModel = _viewModel;
    if (viewModel == null) return;
    setState(() => _pendingDismissIds.add(id));
    if (viewModel.removeWithUndo(id)) _showUndoSnackBar(viewModel, id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_pendingDismissIds.remove(id)) {
        setState(() {});
      }
    });
  }

  /// UX-07: «Eliminar todas» no se puede deshacer; pide confirmación.
  Future<void> _confirmDeleteAll() async {
    final viewModel = _viewModel;
    if (viewModel == null) return;
    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => GlassDialog(
        title: '¿Eliminar todas las notificaciones?',
        message:
            'Se borrarán todas tus notificaciones. Esta acción no se puede '
            'deshacer.',
        actions: [
          PrimaryButton(
            key: const Key('notifications-delete-all-confirm'),
            label: 'Eliminar todas',
            variant: PrimaryButtonVariant.destructive,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
          SecondaryButton(
            label: 'Cancelar',
            expand: true,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await viewModel.deleteAll();
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/app');
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = _viewModel;
    if (viewModel == null) {
      return const SizedBox.shrink();
    }
    return AppScaffoldTemplate(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.contentMaxWidth,
            ),
            child: ListenableBuilder(
              listenable: viewModel,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(onBack: _goBack),
                  OfflineBanner(
                    service: widget.connectivityService,
                    onRetry: () => unawaited(viewModel.refresh()),
                  ),
                  _FilterControls(
                    viewModel: viewModel,
                    onDeleteAll: _confirmDeleteAll,
                  ),
                  if (viewModel.refreshError != null)
                    _RefreshErrorNotice(onRetry: viewModel.refresh),
                  Expanded(
                    child: AppRefreshIndicator(
                      onRefresh: viewModel.refresh,
                      child: _NotificationList(
                        viewModel: viewModel,
                        pendingDismissIds: _pendingDismissIds,
                        onDismissNotification: _onDismissNotification,
                        onOpenNotification: _openNotification,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Volver',
            onPressed: onBack,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.glassFillSoft,
              side: const BorderSide(color: AppColors.glassBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.option),
              ),
            ),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: AppColors.textPrimary,
              size: 20,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          const Expanded(
            child: Text(
              'Notificaciones',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.pageTitle,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterControls extends StatelessWidget {
  const _FilterControls({required this.viewModel, required this.onDeleteAll});

  final NotificationsViewModel viewModel;

  /// Pide confirmación antes de llamar a `deleteAll` (UX-07).
  final VoidCallback onDeleteAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: GlassSurface(
        padding: const EdgeInsets.all(14),
        radius: AppRadii.inner,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (final filter in NotificationsReadFilter.values) ...[
                  Expanded(
                    child: _ReadFilterPill(
                      label: _readFilterLabel(filter),
                      selected: viewModel.readFilter == filter,
                      badgeCount: filter == NotificationsReadFilter.unread
                          ? viewModel.unreadCount
                          : 0,
                      onTap: () => viewModel.setReadFilter(filter),
                    ),
                  ),
                  if (filter != NotificationsReadFilter.values.last)
                    const SizedBox(width: 6),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ActionPillButton(
                  icon: Icons.done_all_rounded,
                  label: 'Marcar todas como leídas',
                  onPressed: viewModel.hasUnread
                      ? viewModel.markAllAsRead
                      : null,
                ),
                _ActionPillButton(
                  key: const Key('notifications-delete-all'),
                  icon: Icons.delete_sweep_outlined,
                  label: 'Eliminar todas',
                  destructive: true,
                  onPressed: viewModel.isEmpty ? null : onDeleteAll,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _readFilterLabel(NotificationsReadFilter filter) {
    return switch (filter) {
      NotificationsReadFilter.all => 'Todas',
      NotificationsReadFilter.unread => 'No leídas',
      NotificationsReadFilter.read => 'Leídas',
    };
  }
}

class _ReadFilterPill extends StatelessWidget {
  const _ReadFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.option),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.option),
              color: selected ? AppColors.accentWhite : AppColors.glassFillSoft,
              border: Border.all(
                color: selected ? AppColors.accentWhite : AppColors.glassBorder,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: selected
                          ? AppColors.textOnAccent
                          : AppColors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (badgeCount > 0) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        color: selected
                            ? AppColors.textOnAccent.withValues(alpha: 0.14)
                            : AppColors.glassFillStrong,
                      ),
                      child: Text(
                        '$badgeCount',
                        style: TextStyle(
                          color: selected
                              ? AppColors.textOnAccent
                              : AppColors.accentWhite,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  const _ActionPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final foreground = destructive
        ? AppColors.dangerText
        : AppColors.textPrimary;
    final background = destructive
        ? AppColors.dangerFill
        : AppColors.glassFillSoft;
    final border = destructive ? AppColors.dangerBorder : AppColors.glassBorder;

    // H-11: se anuncia como botón (y deshabilitado cuando no aplica).
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.42,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                color: background,
                border: Border.all(color: border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: foreground),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationList extends StatelessWidget {
  const _NotificationList({
    required this.viewModel,
    required this.pendingDismissIds,
    required this.onDismissNotification,
    required this.onOpenNotification,
  });

  final NotificationsViewModel viewModel;
  final Set<String> pendingDismissIds;
  final ValueChanged<String> onDismissNotification;
  final ValueChanged<String> onOpenNotification;

  static const _statePadding = EdgeInsets.all(AppSpacing.md);

  /// Los estados sin lista también aceptan pull-to-refresh.
  static Widget _refreshable(Widget state) =>
      PullToRefreshFill(padding: _statePadding, child: state);

  @override
  Widget build(BuildContext context) {
    if (viewModel.notifications.isEmpty &&
        (viewModel.state is AsyncLoading<List<AppNotification>> ||
            !viewModel.hasLoaded)) {
      return const PullToRefreshFill(
        padding: _statePadding,
        child: RemoteLoadingView(message: 'Cargando notificaciones…'),
      );
    }

    if (viewModel.state is AsyncError<List<AppNotification>> &&
        viewModel.notifications.isEmpty) {
      return _refreshable(
        RemoteErrorView(
          icon: Icons.cloud_off_rounded,
          title: 'No pudimos cargar tus notificaciones',
          message: 'Verifica tu conexión e intenta nuevamente.',
          onRetry: viewModel.load,
        ),
      );
    }

    if (viewModel.isEmpty) {
      return _refreshable(
        const RemoteEmptyView(
          icon: Icons.notifications_off_outlined,
          title: 'Sin notificaciones',
          message:
              'Aquí aparecerán tus avisos de inicio de sesión, cambios de '
              'contraseña y recordatorios.',
        ),
      );
    }

    final notifications = viewModel.filteredNotifications;
    if (notifications.isEmpty) {
      // Solo el filtro por estado de lectura está expuesto en la UI, así que
      // el copy habla de ese estado y la acción regresa a «Todas».
      final unreadFilter =
          viewModel.readFilter == NotificationsReadFilter.unread;
      return _refreshable(
        RemoteEmptyView(
          icon: unreadFilter
              ? Icons.done_all_rounded
              : Icons.mark_email_read_outlined,
          title: unreadFilter ? 'Estás al día' : 'Sin notificaciones leídas',
          message: unreadFilter
              ? 'No tienes notificaciones sin leer.'
              : 'Las notificaciones que abras aparecerán aquí.',
          actionLabel: 'Ver todas',
          onAction: viewModel.clearFilters,
        ),
      );
    }

    final visibleNotifications = pendingDismissIds.isEmpty
        ? notifications
        : notifications
              .where(
                (notification) => !pendingDismissIds.contains(notification.id),
              )
              .toList(growable: false);

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      itemCount: visibleNotifications.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final notification = visibleNotifications[index];
        return Dismissible(
          key: ValueKey(notification.id),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [AppColors.dangerFill, AppColors.dangerSolidMid],
              ),
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(color: AppColors.dangerBorder),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Eliminar',
                  style: TextStyle(
                    color: AppColors.accentWhite,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(width: 8),
                Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.accentWhite,
                  size: 22,
                ),
              ],
            ),
          ),
          onDismissed: (_) => onDismissNotification(notification.id),
          child: _NotificationCard(
            notification: notification,
            onOpen: () => onOpenNotification(notification.id),
            onToggleRead: () => viewModel.toggleRead(notification.id),
          ),
        );
      },
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.onOpen,
    required this.onToggleRead,
  });

  final AppNotification notification;

  /// Tocar la tarjeta: marca como leída y navega si hay destino.
  final VoidCallback onOpen;

  /// Botón de icono: único control que alterna leída/no leída.
  final VoidCallback onToggleRead;

  @override
  Widget build(BuildContext context) {
    final unread = !notification.isRead;
    final iconColor = unread
        ? (notification.type == AppNotificationType.newLogin
              ? AppColors.warningText
              : AppColors.accentWhite)
        : AppColors.textMuted;
    final iconBg = unread
        ? (notification.type == AppNotificationType.newLogin
              ? AppColors.warningFill
              : AppColors.glassFillStrong)
        : AppColors.controlFillIdle;
    final iconBorder = unread
        ? (notification.type == AppNotificationType.newLogin
              ? AppColors.warningBorder
              : AppColors.glassBorderStrong)
        : AppColors.glassBorder;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: unread ? 1.0 : 0.78,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(
            color: unread ? AppColors.glassBorderStrong : Colors.transparent,
          ),
        ),
        child: GlassSurface(
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            // H-11: la tarjeta se anuncia como botón; su etiqueta une título,
            // mensaje y estado. El icono de leída/no leída queda como botón
            // aparte dentro de ella.
            child: Semantics(
              container: true,
              button: true,
              child: InkWell(
                onTap: onOpen,
                borderRadius: BorderRadius.circular(AppRadii.card),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: iconBg,
                          borderRadius: BorderRadius.circular(AppRadii.option),
                          border: Border.all(color: iconBorder),
                        ),
                        child: Icon(
                          _iconForType(notification.type),
                          color: iconColor,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                if (unread) ...[
                                  Container(
                                    key: Key(
                                      'notification-unread-dot-${notification.id}',
                                    ),
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: AppColors.accentWhite,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Color(0xCCFFFFFF),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: Text(
                                    notification.title,
                                    style: TextStyle(
                                      color: unread
                                          ? AppColors.textPrimary
                                          : AppColors.textSecondary,
                                      fontSize: 15,
                                      fontWeight: unread
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: notification.isRead
                                      ? 'Marcar como no leída'
                                      : 'Marcar como leída',
                                  onPressed: onToggleRead,
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 32,
                                    height: 32,
                                  ),
                                  padding: EdgeInsets.zero,
                                  icon: Icon(
                                    notification.isRead
                                        ? Icons.mark_email_unread_outlined
                                        : Icons.mark_email_read_outlined,
                                    size: 18,
                                    color: unread
                                        ? AppColors.accentWhite
                                        : AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              notification.message,
                              style: TextStyle(
                                color: unread
                                    ? AppColors.zinc200
                                    : AppColors.textSecondary,
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _MetaPill(
                                  label: notification.type.label,
                                  highlighted: false,
                                ),
                                _MetaPill(
                                  label: unread ? 'Sin leer' : 'Leída',
                                  highlighted: unread,
                                ),
                                Text(
                                  _relativeTime(notification.createdAt),
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label, required this.highlighted});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.badge),
        color: highlighted
            ? AppColors.glassFillStrong
            : AppColors.controlFillIdle,
        border: Border.all(
          color: highlighted
              ? AppColors.glassBorderStrong
              : AppColors.glassBorder,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: highlighted ? AppColors.accentWhite : AppColors.textMuted,
          fontSize: 11,
          fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }
}

/// Error inline cuando falla una recarga y la lista ya está en pantalla.
class _RefreshErrorNotice extends StatelessWidget {
  const _RefreshErrorNotice({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: RemoteErrorView(
        compact: true,
        icon: Icons.cloud_off_rounded,
        title: 'No se pudo actualizar',
        message: 'Mostramos la última lista cargada.',
        onRetry: () => unawaited(onRetry()),
      ),
    );
  }
}

IconData _iconForType(AppNotificationType type) {
  return switch (type) {
    AppNotificationType.newLogin => Icons.login_rounded,
    AppNotificationType.passwordChanged => Icons.lock_reset_rounded,
    AppNotificationType.reminder => Icons.notifications_active_outlined,
  };
}

String _relativeTime(DateTime date) {
  final difference = DateTime.now().difference(date);
  if (difference.inMinutes < 1) return 'Ahora';
  if (difference.inMinutes < 60) return 'Hace ${difference.inMinutes} min';
  if (difference.inHours < 24) return 'Hace ${difference.inHours} h';
  if (difference.inDays < 7) return 'Hace ${difference.inDays} d';
  return '${date.day}/${date.month}/${date.year}';
}
