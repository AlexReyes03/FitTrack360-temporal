import 'dart:async';

import 'package:fit_track_360/core/async_state.dart';
import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/workouts/data/workout_session.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_history_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_workouts_repository.dart';

List<WorkoutSession> _sessions(int count) => [
  for (var i = 0; i < count; i++)
    fakeSession(
      id: 's$i',
      startedAt: DateTime.utc(2026, 11, 30).subtract(Duration(hours: i)),
    ),
];

List<String> _ids(WorkoutHistoryViewModel vm) =>
    (vm.state as AsyncData<List<WorkoutSession>>).data
        .map((s) => s.id)
        .toList();

void main() {
  group('WorkoutHistoryViewModel (AUD-07)', () {
    test('load pide la página 1 y calcula hasMore con el total', () async {
      final repo = FakeWorkoutsRepository(sessions: _sessions(5));
      final vm = WorkoutHistoryViewModel(repo, pageSize: 2);

      await vm.load();

      expect(repo.requestedPages, [1]);
      expect(_ids(vm), ['s0', 's1']);
      expect(vm.page, 1);
      expect(vm.hasMore, isTrue);
    });

    test(
      'loadMore agrega las páginas siguientes hasta agotar el total',
      () async {
        final repo = FakeWorkoutsRepository(sessions: _sessions(5));
        final vm = WorkoutHistoryViewModel(repo, pageSize: 2);
        await vm.load();

        await vm.loadMore();
        expect(_ids(vm), ['s0', 's1', 's2', 's3']);
        expect(vm.hasMore, isTrue);

        await vm.loadMore();
        expect(_ids(vm), ['s0', 's1', 's2', 's3', 's4']);
        expect(vm.hasMore, isFalse);

        await vm.loadMore();
        expect(repo.requestedPages, [1, 2, 3]);
      },
    );

    test('loadMore no duplica sesiones si la página se desplazó', () async {
      final sessions = _sessions(4);
      final repo = FakeWorkoutsRepository(sessions: sessions);
      final vm = WorkoutHistoryViewModel(repo, pageSize: 2);
      await vm.load();

      // Se registró una sesión nueva: s1 pasa a la página 2.
      sessions.insert(0, fakeSession(id: 'nueva'));
      await vm.loadMore();

      expect(_ids(vm), ['s0', 's1', 's2']);
    });

    test(
      'un error en la página 2 conserva la 1 y permite reintentar',
      () async {
        final repo = FakeWorkoutsRepository(sessions: _sessions(3))
          ..pageErrors[2] = const AuthApiException('No se pudo conectar.');
        final vm = WorkoutHistoryViewModel(repo, pageSize: 2);
        await vm.load();

        await vm.loadMore();
        expect(_ids(vm), ['s0', 's1']);
        expect(vm.loadMoreError, 'No se pudo conectar.');
        expect(vm.hasMore, isTrue);
        expect(vm.loadingMore, isFalse);

        repo.pageErrors.clear();
        await vm.loadMore();
        expect(_ids(vm), ['s0', 's1', 's2']);
        expect(vm.loadMoreError, isNull);
      },
    );

    test('un error genérico en loadMore usa un mensaje propio', () async {
      final repo = FakeWorkoutsRepository(sessions: _sessions(3))
        ..pageErrors[2] = StateError('x');
      final vm = WorkoutHistoryViewModel(repo, pageSize: 2);
      await vm.load();
      await vm.loadMore();
      expect(vm.loadMoreError, 'No se pudieron cargar más sesiones.');
    });

    test('refresh reinicia en la página 1 sin duplicar ni vaciar', () async {
      final repo = FakeWorkoutsRepository(sessions: _sessions(5));
      final vm = WorkoutHistoryViewModel(repo, pageSize: 2);
      await vm.load();
      await vm.loadMore();
      expect(vm.page, 2);

      repo.pageGate = Completer<void>();
      final refreshing = vm.refresh();
      expect(vm.refreshing, isTrue);
      expect(_ids(vm), ['s0', 's1', 's2', 's3']);
      repo.pageGate!.complete();
      await refreshing;

      expect(_ids(vm), ['s0', 's1']);
      expect(vm.page, 1);
      expect(vm.hasMore, isTrue);
      expect(repo.requestedPages, [1, 2, 1]);
    });

    test('si refresh falla conserva la lista y expone el error', () async {
      final repo = FakeWorkoutsRepository(sessions: _sessions(3));
      final vm = WorkoutHistoryViewModel(repo, pageSize: 2);
      await vm.load();

      repo.listError = StateError('sin red');
      await vm.refresh();

      expect(_ids(vm), ['s0', 's1']);
      expect(vm.refreshError, 'No se pudo actualizar el historial.');
    });

    test('una respuesta vieja de loadMore se descarta tras refresh', () async {
      final repo = FakeWorkoutsRepository(sessions: _sessions(5));
      final vm = WorkoutHistoryViewModel(repo, pageSize: 2);
      await vm.load();

      repo.pageGate = Completer<void>();
      final more = vm.loadMore();
      final refreshed = vm.refresh();
      repo.pageGate!.complete();
      await Future.wait([more, refreshed]);

      expect(_ids(vm), ['s0', 's1']);
      expect(vm.page, 1);
    });

    test('sin sesiones queda vacío y sin más páginas', () async {
      final vm = WorkoutHistoryViewModel(
        FakeWorkoutsRepository(sessions: []),
        pageSize: 2,
      );
      await vm.load();
      expect(vm.state, isA<AsyncEmpty<List<WorkoutSession>>>());
      expect(vm.hasMore, isFalse);
    });

    test('error en la página 1 deja AsyncError', () async {
      final repo = FakeWorkoutsRepository(
        sessions: _sessions(2),
        listError: const AuthApiException('No se pudo conectar.'),
      );
      final vm = WorkoutHistoryViewModel(repo);
      await vm.load();
      expect(vm.state, isA<AsyncError<List<WorkoutSession>>>());
    });

    test('la sesión expirada se marca para ir a /login', () async {
      final repo = FakeWorkoutsRepository(sessions: _sessions(3))
        ..pageErrors[2] = const SessionExpiredException();
      final vm = WorkoutHistoryViewModel(repo, pageSize: 2);
      await vm.load();
      await vm.loadMore();
      expect(vm.sessionExpired, isTrue);
      expect(_ids(vm), ['s0', 's1']);
    });
  });
}
