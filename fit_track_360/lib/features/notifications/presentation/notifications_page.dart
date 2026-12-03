import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/format/app_format.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/network/remote_error_message.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../auth/data/auth_api.dart';
import '../../../design_system/components/app_snack_bar.dart';
import '../../../design_system/components/glass_dialog.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/page_header.dart';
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
    if (viewModel != null && !_didTriggerInitialLoad) {
      _didTriggerInitialLoad = true;
      scheduleMicrotask(() {
        if (!mounted) return;
        if (!viewModel.hasLoaded || viewModel.sessionExpired) {
          if (viewModel.sessionExpired) {
            viewModel.clearOnLogout();
          }
          unawaited(viewModel.load());
          return;
        }
        // QA-12 (H-03): la lista ya cargada (aunque esté vacía) se vuelve a
        // pedir al abrir la vista, conservándola; si falla, se avisa en vez
        // de mostrar en silencio lo de antes.
        unawaited(viewModel.refresh());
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
    final controller = showAppSnackBar(
      context,
      message: notificationDeletedMessage,
      actionLabel: 'Deshacer',
      onAction: () => viewModel.undoRemove(id),
      // «Deshacer» es opcional: el aviso expira solo y entonces se borra.
      persist: false,
    );
    if (controller == null) {
      unawaited(viewModel.confirmRemove(id));
      return;
    }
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
            'Se eliminarán todas tus notificaciones. Esta acción no se puede '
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
      header: PageHeader(title: 'Notificaciones', onBack: _goBack),
      body: SafeArea(
        top: false,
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
                  OfflineBanner(
                    service: widget.connectivityService,
                    onRetry: () => unawaited(viewModel.refresh()),
                  ),
                  _FilterControls(
                    viewModel: viewModel,
                    onDeleteAll: _confirmDeleteAll,
                  ),
                  // Con la lista vacía el error ocupa su lugar (abajo).
                  if (viewModel.refreshError case final error?
                      when !viewModel.isEmpty)
                    _RefreshErrorNotice(
                      error: error,
                      onRetry: viewModel.refresh,
                    ),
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
        padding: const EdgeInsets.all(AppSpacing.sm),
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
                    const SizedBox(width: AppSpacing.xs),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xxs,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SecondaryButton(
                  icon: Icons.done_all_rounded,
                  label: 'Marcar todas como leídas',
                  size: SecondaryButtonSize.compact,
                  onPressed: viewModel.hasUnread
                      ? viewModel.markAllAsRead
                      : null,
                ),
                SecondaryButton(
                  key: const Key('notifications-delete-all'),
                  icon: Icons.delete_sweep_outlined,
                  label: 'Eliminar todas',
                  size: SecondaryButtonSize.compact,
                  variant: SecondaryButtonVariant.destructive,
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

/// Opción del grupo «Todas / No leídas / Leídas»: 48 dp de alto (#226),
/// anunciada como botón con su estado de selección.
class _ReadFilterPill extends StatelessWidget {
  const _ReadFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  /// Mínimo accesible del área táctil.
  static const double _minHeight = 48;

  final String label;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected
        ? AppColors.textOnAccent
        : AppColors.textPrimary;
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
            constraints: const BoxConstraints(minHeight: _minHeight),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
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
                    style: AppTypography.label.copyWith(
                      color: foreground,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (badgeCount > 0) ...[
                    const SizedBox(width: AppSpacing.xxs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xxs,
                        vertical: AppSpacing.hairline,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        // Sobre el chip blanco basta el contorno oscuro.
                        color: selected ? null : AppColors.glassFillStrong,
                        border: selected
                            ? Border.all(color: AppColors.textOnAccent)
                            : null,
                      ),
                      child: Text(
                        '$badgeCount',
                        style: AppTypography.micro.copyWith(
                          color: selected
                              ? AppColors.textOnAccent
                              : AppColors.accentWhite,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0,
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

    // QA-12 (H-03): si la recarga falla y no hay avisos que conservar, se
    // muestra el error y no «Sin notificaciones», que no se puede confirmar.
    final refreshFailed = viewModel.refreshError != null;
    if ((viewModel.state is AsyncError<List<AppNotification>> ||
            refreshFailed) &&
        viewModel.notifications.isEmpty) {
      return _refreshable(
        RemoteErrorView(
          key: const Key('notifications-error'),
          icon: Icons.cloud_off_rounded,
          title: 'No se pudieron cargar tus notificaciones',
          // Mismo texto que el resto de las pestañas (QA-16, N-03).
          message: remoteErrorMessage(
            viewModel.refreshError ?? viewModel.state.errorOrNull,
          ),
          onRetry: refreshFailed ? viewModel.refresh : viewModel.load,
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
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.cardPadding,
            ),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [AppColors.dangerFill, AppColors.dangerSolidMid],
              ),
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(color: AppColors.dangerBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Eliminar',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.accentWhite,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                const Icon(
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

  /// Área táctil mínima del botón de leída/no leída (#226).
  static const double _toggleSize = 48;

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

    // #226: el aviso leído ya no se atenúa con opacidad (dejaba el texto en
    // ~3.6:1). Se distingue por peso, punto, borde e icono, y su texto usa
    // `textSecondary`, que cumple 4.5:1 sobre el vidrio más claro.
    return DecoratedBox(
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
                // El botón de 48 dp ocupa la esquina superior derecha; el
                // resto conserva el respiro de 16 dp.
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.base,
                  AppSpacing.xxs,
                  AppSpacing.xxs,
                  AppSpacing.base,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Container(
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
                                        color: AppColors.glassSpecular,
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                              ],
                              Expanded(
                                child: Text(
                                  notification.title,
                                  style: AppTypography.cardTitle.copyWith(
                                    color: unread
                                        ? AppColors.textPrimary
                                        : AppColors.textSecondary,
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
                                constraints: const BoxConstraints.tightFor(
                                  width: _toggleSize,
                                  height: _toggleSize,
                                ),
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  notification.isRead
                                      ? Icons.mark_email_unread_outlined
                                      : Icons.mark_email_read_outlined,
                                  size: 18,
                                  color: unread
                                      ? AppColors.accentWhite
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.sm,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  notification.message,
                                  style: AppTypography.body.copyWith(
                                    color: unread
                                        ? AppColors.zinc200
                                        : AppColors.textSecondary,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Wrap(
                                  spacing: AppSpacing.xs,
                                  runSpacing: AppSpacing.xxs,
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
                                      notificationRelativeTime(
                                        notification.createdAt,
                                      ),
                                      style: AppTypography.meta.copyWith(
                                        fontWeight: FontWeight.w500,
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
                  ],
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
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.hairline,
      ),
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
        style: AppTypography.micro.copyWith(
          // `textSecondary` y no `textMuted`: la píldora va dentro del vidrio.
          color: highlighted ? AppColors.accentWhite : AppColors.textSecondary,
          fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// Error inline cuando falla una recarga y la lista ya está en pantalla.
class _RefreshErrorNotice extends StatelessWidget {
  const _RefreshErrorNotice({required this.error, required this.onRetry});

  final Object error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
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
        // Mismo aviso que Comidas: el motivo con el texto del glosario.
        message: error is AuthApiException
            ? error.message
            : apiNetworkErrorMessage,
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
    AppNotificationType.system => Icons.campaign_outlined,
  };
}

/// Antigüedad del aviso: «Ahora», «Hace 5 min» y «Hace 3 h» dentro del mismo
/// día; después, el día relativo del glosario («Ayer», «Hace 3 días» o la
/// fecha larga, vía [AppFormat.relativeDay]).
@visibleForTesting
String notificationRelativeTime(DateTime date, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final local = date.toLocal();
  final difference = current.difference(local);
  if (difference.inMinutes < 1) return 'Ahora';
  if (difference.inMinutes < 60) return 'Hace ${difference.inMinutes} min';
  final sameDay =
      local.year == current.year &&
      local.month == current.month &&
      local.day == current.day;
  if (sameDay) return 'Hace ${difference.inHours} h';
  return AppFormat.relativeDay(local, now: current);
}
