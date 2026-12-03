import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/remote_state_views.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../../design_system/widgets/ds_text_field.dart';
import '../../auth/data/auth_api.dart';
import '../../home/presentation/widgets/home_navigation_shell.dart';
import '../data/exercise.dart';
import '../data/exercises_api.dart';
import 'widgets/exercise_card.dart';
import 'widgets/exercise_filters.dart';
import '../../../core/format/app_format.dart';

/// Catálogo de ejercicios: búsqueda, filtros y carga incremental.
class ExercisesPage extends StatefulWidget {
  const ExercisesPage({super.key, this.api, this.connectivityService});

  final ExercisesApi? api;
  final ConnectivityService? connectivityService;

  @override
  State<ExercisesPage> createState() => _ExercisesPageState();
}

class _ExercisesPageState extends State<ExercisesPage> {
  static const int _pageSize = ExercisesApi.defaultPageSize;
  static const Duration _searchDebounce = Duration(milliseconds: 350);

  // El cliente solo se crea (y se libera) si la página no recibió una API.
  late final ApiClient? _ownedClient = widget.api == null ? ApiClient() : null;
  late final ExercisesApi _api = widget.api ?? ExercisesApi(_ownedClient!);
  late final ConnectivityService _connectivity =
      widget.connectivityService ?? ConnectivityService();
  StreamSubscription<bool>? _connectivitySubscription;

  final TextEditingController _searchController = TextEditingController();
  Timer? _searchTimer;
  final ScrollController _scrollController = ScrollController();
  bool _loadingMore = false;
  bool _moreError = false;

  /// Falló el pull-to-refresh con datos en pantalla: se conservan y se
  /// muestra el error en línea (UX-03).
  bool _refreshError = false;

  AsyncState<ExercisePage> _state = const AsyncLoading<ExercisePage>();

  String? _bodyPart;
  String? _equipment;
  String? _target;
  int _page = 1;

  /// Los tres desplegables están a la vista. QA-16 (N-06): al elegir un
  /// filtro se pliegan para que la lista recupere espacio; el botón
  /// «Filtros (N)» los vuelve a abrir.
  bool _filtersExpanded = true;

  /// Descarta respuestas viejas cuando el usuario cambia de filtro rápido.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _connectivitySubscription = _connectivity.onStatusChange.listen(
      _onConnectivityChange,
      onError: (_) {}, // Un fallo del plugin no debe tumbar la pantalla.
    );
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _searchTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    _ownedClient?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // Una carga explícita (filtro, página, reintento) descarta el debounce
    // pendiente; si no, vencería después y volvería a la página 1.
    _searchTimer?.cancel();
    final requestId = ++_requestId;
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    setState(() {
      _page = 1;
      _loadingMore = false;
      _moreError = false;
      _refreshError = false;
      _state = const AsyncLoading<ExercisePage>();
    });
    try {
      final result = await _api.fetchPage(
        query: _searchController.text,
        bodyPart: _bodyPart,
        equipment: _equipment,
        target: _target,
        page: _page,
        pageSize: _pageSize,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _state = result.items.isEmpty
            ? const AsyncEmpty<ExercisePage>()
            : AsyncData<ExercisePage>(result);
      });
    } on SessionExpiredException {
      if (mounted && requestId == _requestId) context.go('/login');
    } catch (error, stackTrace) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _state = AsyncError<ExercisePage>(error, stackTrace));
    }
  }

  /// Pull-to-refresh: vuelve a pedir la primera página sin vaciar la lista.
  /// Sin datos en pantalla (carga, vacío o error) equivale a [_load].
  Future<void> _refresh() async {
    if (_state is! AsyncData<ExercisePage>) return _load();
    _searchTimer?.cancel();
    final requestId = ++_requestId;
    setState(() {
      _loadingMore = false;
      _moreError = false;
    });
    try {
      final result = await _api.fetchPage(
        query: _searchController.text,
        bodyPart: _bodyPart,
        equipment: _equipment,
        target: _target,
        page: 1,
        pageSize: _pageSize,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _page = 1;
        _refreshError = false;
        _state = result.items.isEmpty
            ? const AsyncEmpty<ExercisePage>()
            : AsyncData<ExercisePage>(result);
      });
    } on SessionExpiredException {
      if (mounted && requestId == _requestId) context.go('/login');
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _refreshError = true);
    }
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 300) _loadMore();
  }

  Future<void> _loadMore() async {
    final state = _state;
    if (state is! AsyncData<ExercisePage> ||
        _loadingMore ||
        _moreError ||
        !state.data.hasNext ||
        _searchTimer?.isActive == true) {
      return;
    }
    final previous = state.data;
    final requestId = _requestId;
    setState(() => _loadingMore = true);
    try {
      final result = await _api.fetchPage(
        query: _searchController.text,
        bodyPart: _bodyPart,
        equipment: _equipment,
        target: _target,
        page: previous.page + 1,
        pageSize: _pageSize,
      );
      if (!mounted || requestId != _requestId) return;
      final ids = previous.items.map((item) => item.id).toSet();
      setState(() {
        _page = result.page;
        _loadingMore = false;
        _state = AsyncData(
          ExercisePage(
            items: [
              ...previous.items,
              ...result.items.where((item) => ids.add(item.id)),
            ],
            total: result.total,
            page: result.page,
            pageSize: result.pageSize,
          ),
        );
      });
    } on SessionExpiredException {
      if (mounted && requestId == _requestId) context.go('/login');
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loadingMore = false;
        _moreError = true;
      });
    }
  }

  /// Al recuperar la red, recarga solo si la última carga falló.
  void _onConnectivityChange(bool online) {
    if (online && mounted && _state is AsyncError) _load();
  }

  /// La tecla «Buscar» del teclado busca sin esperar el debounce.
  void _onSearchSubmitted(String _) {
    setState(() => _page = 1);
    _load();
  }

  void _onSearchChanged(String _) {
    _searchTimer?.cancel();
    _requestId++;
    _searchTimer = Timer(_searchDebounce, () {
      if (!mounted) return;
      setState(() => _page = 1);
      _load();
    });
  }

  void _onBodyPartChanged(String? value) {
    setState(() {
      _bodyPart = value;
      _page = 1;
      if (value != null) _filtersExpanded = false;
    });
    _load();
  }

  void _onEquipmentChanged(String? value) {
    setState(() {
      _equipment = value;
      _page = 1;
      if (value != null) _filtersExpanded = false;
    });
    _load();
  }

  void _onTargetChanged(String? value) {
    setState(() {
      _target = value;
      _page = 1;
      if (value != null) _filtersExpanded = false;
    });
    _load();
  }

  void _clearFilters() {
    _searchTimer?.cancel();
    _searchController.clear();
    setState(() {
      _bodyPart = null;
      _equipment = null;
      _target = null;
      _page = 1;
    });
    _load();
  }

  /// Desplegables con un valor elegido (la búsqueda no cuenta).
  int get _activeFilterCount =>
      [_bodyPart, _equipment, _target].where((value) => value != null).length;

  void _toggleFilters() => setState(() => _filtersExpanded = !_filtersExpanded);

  bool get _hasFilters =>
      _searchController.text.trim().isNotEmpty ||
      _bodyPart != null ||
      _equipment != null ||
      _target != null;

  void _openDetail(Exercise exercise) {
    context.push('/app/ejercicios/${exercise.id}');
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go('/app');
  }

  @override
  Widget build(BuildContext context) {
    final embedded = HomeNavigationShell.isEmbedded(context);
    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.contentMaxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.md,
                embedded ? AppSpacing.sm : AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: PageHeader(
                title: 'Ejercicios',
                // Como pestaña raíz del shell no hay a dónde regresar.
                showBack: !embedded || HomeNavigationShell.canGoBack(context),
                onBack: _goBack,
              ),
            ),
            OfflineBanner(service: _connectivity, onRetry: _load),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: DsTextField(
                controller: _searchController,
                label: 'Buscar',
                // El catálogo aún no trae `nameEs`: la búsqueda solo encuentra
                // nombres en inglés hasta que el seed tenga traducciones.
                hint: 'Nombre en inglés, p. ej. «squat»',
                textInputAction: TextInputAction.search,
                onChanged: _onSearchChanged,
                onSubmitted: _onSearchSubmitted,
              ),
            ),
            // QA-16 (N-06): «Filtros» pliega los desplegables y comparte
            // renglón con «Limpiar filtros», así la lista no queda en una
            // franja pequeña cuando hay un filtro activo.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  SecondaryButton(
                    key: const Key('exercises-toggle-filters'),
                    icon: _filtersExpanded
                        ? Icons.expand_less_rounded
                        : Icons.tune_rounded,
                    label: _activeFilterCount == 0
                        ? 'Filtros'
                        : 'Filtros ($_activeFilterCount)',
                    semanticLabel: _filtersLabel,
                    size: SecondaryButtonSize.compact,
                    selected: _activeFilterCount > 0,
                    onPressed: _toggleFilters,
                  ),
                  if (_hasFilters && _state is! AsyncEmpty<ExercisePage>)
                    SecondaryButton(
                      key: const Key('exercises-clear-filters'),
                      icon: Icons.filter_alt_off_outlined,
                      label: 'Limpiar filtros',
                      size: SecondaryButtonSize.compact,
                      onPressed: _clearFilters,
                    ),
                ],
              ),
            ),
            if (_filtersExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  0,
                ),
                child: ExerciseFilters(
                  bodyPart: _bodyPart,
                  equipment: _equipment,
                  target: _target,
                  onBodyPartChanged: _onBodyPartChanged,
                  onEquipmentChanged: _onEquipmentChanged,
                  onTargetChanged: _onTargetChanged,
                ),
              ),
            if (_refreshError && _state is AsyncData<ExercisePage>)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  0,
                ),
                child: RemoteErrorView(
                  compact: true,
                  icon: Icons.cloud_off_rounded,
                  title: 'No se pudo actualizar',
                  message: 'Mostramos la última lista cargada.',
                  onRetry: () => unawaited(_refresh()),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: AppRefreshIndicator(
                onRefresh: _refresh,
                child: AsyncStateView<ExercisePage>(
                  state: _state,
                  onRetry: _load,
                  loadingBuilder: () => _refreshable(
                    const RemoteLoadingView(message: 'Cargando ejercicios…'),
                  ),
                  emptyBuilder: _empty,
                  errorBuilder: (error, _) => _error(error),
                  dataBuilder: _results,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (embedded) {
      return Scaffold(backgroundColor: Colors.transparent, body: content);
    }
    return AppScaffoldTemplate(body: SafeArea(child: content));
  }

  /// Los estados sin lista también aceptan pull-to-refresh.
  static Widget _refreshable(Widget state) => PullToRefreshFill(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: state,
  );

  Widget _results(ExercisePage page) {
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      itemCount: page.items.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text(
              _resultsLabel(page.total),
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }
        if (index <= page.items.length) {
          final exercise = page.items[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: ExerciseCard(
              exercise: exercise,
              onTap: () => _openDetail(exercise),
            ),
          );
        }
        if (_loadingMore) return const _LoadMoreProgress();
        if (_moreError) {
          return _LoadMoreError(
            onRetry: () {
              setState(() => _moreError = false);
              _loadMore();
            },
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  /// Nombre accesible del botón «Filtros»: qué hace y cuántos hay activos.
  String get _filtersLabel {
    final action = _filtersExpanded ? 'Ocultar filtros' : 'Mostrar filtros';
    final count = _activeFilterCount;
    if (count == 0) return action;
    return '$action, ${AppFormat.count(count, 'activo', 'activos')}';
  }

  String _resultsLabel(int total) =>
      AppFormat.count(total, 'resultado', 'resultados');

  Widget _empty() {
    return _refreshable(
      RemoteEmptyView(
        icon: _hasFilters
            ? Icons.search_off_rounded
            : Icons.fitness_center_rounded,
        title: _hasFilters ? 'Sin resultados' : 'Sin ejercicios',
        message: _hasFilters
            ? 'No encontramos ejercicios con esos filtros.'
            : 'El catálogo todavía no tiene ejercicios.',
        actionLabel: _hasFilters ? 'Limpiar filtros' : null,
        onAction: _hasFilters ? _clearFilters : null,
      ),
    );
  }

  Widget _error(Object error) {
    return _refreshable(
      RemoteErrorView(
        icon: Icons.cloud_off_rounded,
        title: 'No se pudo cargar el catálogo',
        message: error is AuthApiException
            ? error.message
            : apiNetworkErrorMessage,
        onRetry: _load,
      ),
    );
  }
}

/// Pie de la lista mientras llega la siguiente página.
class _LoadMoreProgress extends StatelessWidget {
  const _LoadMoreProgress();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // El texto ya se anuncia en la región viva.
            const RemoteLoadingIndicator(size: 18, semanticLabel: null),
            const SizedBox(width: AppSpacing.sm),
            Text(
              'Cargando más ejercicios…',
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pie de la lista cuando falló la carga de la siguiente página: el error
/// en línea común del DS (UX-03, #223).
class _LoadMoreError extends StatelessWidget {
  const _LoadMoreError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: RemoteErrorView(
        compact: true,
        icon: Icons.cloud_off_rounded,
        title: 'No se pudieron cargar más ejercicios',
        message: 'Revisa tu conexión e inténtalo de nuevo.',
        retrySemanticLabel: 'Reintentar carga de ejercicios',
        onRetry: onRetry,
      ),
    );
  }
}
