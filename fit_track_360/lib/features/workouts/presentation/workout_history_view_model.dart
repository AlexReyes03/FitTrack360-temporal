import 'package:flutter/foundation.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart';
import '../../auth/data/auth_api.dart';
import '../data/workout_session.dart';
import '../data/workouts_api.dart';
import '../domain/workouts_repository.dart';

/// Historial de Entrenamientos con carga incremental (AUD-07, #267).
///
/// - [load] muestra la carga y pide la página 1 (al abrir, reintentar o volver
///   a la pestaña).
/// - [refresh] (pull-to-refresh) pide la página 1 **conservando** la lista
///   visible; si falla, deja [refreshError] y no vacía nada.
/// - [loadMore] agrega la página siguiente sin duplicar sesiones; si falla,
///   conserva lo cargado y deja [loadMoreError].
class WorkoutHistoryViewModel extends ChangeNotifier {
  WorkoutHistoryViewModel(
    this._repository, {
    this.pageSize = WorkoutsApi.defaultPageSize,
  });

  final WorkoutsRepository _repository;
  final int pageSize;

  AsyncState<List<WorkoutSession>> _state = const AsyncLoading();
  final List<WorkoutSession> _items = [];
  int _page = 0;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _refreshing = false;
  String? _loadMoreError;
  String? _refreshError;
  bool _sessionExpired = false;
  int _requestId = 0;
  bool _disposed = false;

  AsyncState<List<WorkoutSession>> get state => _state;

  /// Última página cargada (0 antes de la primera).
  int get page => _page;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get refreshing => _refreshing;
  String? get loadMoreError => _loadMoreError;
  String? get refreshError => _refreshError;

  /// La vista navega a `/login` cuando se vuelve true.
  bool get sessionExpired => _sessionExpired;

  /// Carga la página 1 desde cero, con estado de carga.
  Future<void> load() async {
    final requestId = ++_requestId;
    _items.clear();
    _page = 0;
    _hasMore = false;
    _loadingMore = false;
    _refreshing = false;
    _loadMoreError = null;
    _refreshError = null;
    _state = const AsyncLoading();
    _notify();
    try {
      final first = await _repository.fetchPage(page: 1, pageSize: pageSize);
      if (_stale(requestId)) return;
      _replaceWith(first.items, first.page, first.hasNext);
    } on SessionExpiredException {
      if (_stale(requestId)) return;
      _sessionExpired = true;
    } catch (error, stackTrace) {
      if (_stale(requestId)) return;
      _state = AsyncError(error, stackTrace);
    }
    _notify();
  }

  /// Pull-to-refresh: vuelve a la página 1 sin vaciar la lista visible.
  Future<void> refresh() async {
    if (_state is! AsyncData<List<WorkoutSession>> &&
        _state is! AsyncEmpty<List<WorkoutSession>>) {
      return load();
    }
    if (_refreshing) return;
    final requestId = ++_requestId;
    _refreshing = true;
    _loadingMore = false;
    _refreshError = null;
    _notify();
    try {
      final first = await _repository.fetchPage(page: 1, pageSize: pageSize);
      if (_stale(requestId)) return;
      _items.clear();
      _loadMoreError = null;
      _replaceWith(first.items, first.page, first.hasNext);
    } on SessionExpiredException {
      if (_stale(requestId)) return;
      _sessionExpired = true;
    } catch (error) {
      if (_stale(requestId)) return;
      _refreshError = _message(error, 'No se pudo actualizar el historial.');
    } finally {
      if (!_stale(requestId)) _refreshing = false;
    }
    _notify();
  }

  /// Pide la página siguiente si hay más y no hay otra petición en curso.
  Future<void> loadMore() async {
    if (!_hasMore ||
        _loadingMore ||
        _refreshing ||
        _state is! AsyncData<List<WorkoutSession>>) {
      return;
    }
    final requestId = _requestId;
    _loadingMore = true;
    _loadMoreError = null;
    _notify();
    try {
      final next = await _repository.fetchPage(
        page: _page + 1,
        pageSize: pageSize,
      );
      if (_stale(requestId)) return;
      // Si se registró una sesión entre páginas, el desplazamiento repite la
      // última sesión ya mostrada: se filtra por id.
      final known = {for (final session in _items) session.id};
      _items.addAll(next.items.where((session) => known.add(session.id)));
      _page = next.page;
      _hasMore = next.hasNext;
      _state = AsyncData(List.unmodifiable(_items));
    } on SessionExpiredException {
      if (_stale(requestId)) return;
      _sessionExpired = true;
    } catch (error) {
      if (_stale(requestId)) return;
      _loadMoreError = _message(error, 'No se pudieron cargar más sesiones.');
    } finally {
      if (!_stale(requestId)) _loadingMore = false;
    }
    _notify();
  }

  void _replaceWith(List<WorkoutSession> items, int page, bool hasNext) {
    final known = <String>{};
    _items.addAll(items.where((session) => known.add(session.id)));
    _page = page;
    _hasMore = hasNext;
    _state = AsyncState.fromData(List<WorkoutSession>.unmodifiable(_items));
  }

  bool _stale(int requestId) => _disposed || requestId != _requestId;

  static String _message(Object error, String fallback) =>
      error is AuthApiException ? error.message : fallback;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
