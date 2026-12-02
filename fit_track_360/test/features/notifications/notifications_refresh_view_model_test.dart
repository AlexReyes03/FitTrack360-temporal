import 'dart:async';

import 'package:fit_track_360/core/async_state.dart';
import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/features/notifications/domain/app_notification.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_notifications_repository.dart';

/// UX-03: una recarga nunca borra lo que ya se mostró. Si falla, la lista se
/// conserva y el error queda en [NotificationsViewModel.refreshError].
void main() {
  Future<(NotificationsViewModel, FakeRefreshNotificationsRepository)>
  loaded() async {
    final repository = FakeRefreshNotificationsRepository(seed: refreshSeed());
    final viewModel = NotificationsViewModel(repository: repository);
    addTearDown(viewModel.dispose);
    await viewModel.load();
    return (viewModel, repository);
  }

  test(
    'refresh con datos no pasa por AsyncLoading y marca isRefreshing',
    () async {
      final (viewModel, repository) = await loaded();
      final completer = Completer<List<AppNotification>>();
      repository.fetchCompleter = completer;
      final states = <AsyncState<List<AppNotification>>>[];
      viewModel.addListener(() => states.add(viewModel.state));

      final future = viewModel.refresh();
      expect(viewModel.isRefreshing, isTrue);
      expect(viewModel.state, isA<AsyncData<List<AppNotification>>>());

      completer.complete(refreshSeed().take(1).toList());
      await future;

      expect(viewModel.isRefreshing, isFalse);
      expect(viewModel.notifications.map((n) => n.id), ['n-login']);
      expect(states.whereType<AsyncLoading<List<AppNotification>>>(), isEmpty);
    },
  );

  test('si la recarga falla conserva la lista y expone refreshError', () async {
    final (viewModel, repository) = await loaded();
    repository.fetchError = Exception('sin red');

    await viewModel.refresh();

    expect(viewModel.state, isA<AsyncData<List<AppNotification>>>());
    expect(viewModel.notifications, hasLength(2));
    expect(viewModel.refreshError, isNotNull);
    expect(viewModel.isRefreshing, isFalse);
    expect(viewModel.unreadCount, 1);
  });

  test('una recarga exitosa limpia refreshError', () async {
    final (viewModel, repository) = await loaded();
    repository.fetchError = Exception('sin red');
    await viewModel.refresh();
    expect(viewModel.refreshError, isNotNull);

    repository.fetchError = null;
    await viewModel.refresh();

    expect(viewModel.refreshError, isNull);
  });

  test(
    'con la lista vacía también conserva el estado y avisa inline',
    () async {
      final repository = FakeRefreshNotificationsRepository();
      final viewModel = NotificationsViewModel(repository: repository);
      addTearDown(viewModel.dispose);
      await viewModel.load();
      expect(viewModel.state, isA<AsyncEmpty<List<AppNotification>>>());

      repository.fetchError = Exception('sin red');
      await viewModel.refresh();

      expect(viewModel.state, isA<AsyncEmpty<List<AppNotification>>>());
      expect(viewModel.refreshError, isNotNull);
    },
  );

  test('sin nada cargado, refresh se comporta como load', () async {
    final repository = FakeRefreshNotificationsRepository(seed: refreshSeed())
      ..fetchError = Exception('sin red');
    final viewModel = NotificationsViewModel(repository: repository);
    addTearDown(viewModel.dispose);
    await viewModel.load();
    expect(viewModel.state, isA<AsyncError<List<AppNotification>>>());

    repository.fetchError = null;
    final completer = Completer<List<AppNotification>>();
    repository.fetchCompleter = completer;
    final future = viewModel.refresh();
    expect(viewModel.state, isA<AsyncLoading<List<AppNotification>>>());

    completer.complete(refreshSeed());
    await future;
    expect(viewModel.state, isA<AsyncData<List<AppNotification>>>());
    expect(viewModel.refreshError, isNull);
  });

  test('ignora un segundo refresh mientras hay uno en vuelo', () async {
    final (viewModel, repository) = await loaded();
    final completer = Completer<List<AppNotification>>();
    repository.fetchCompleter = completer;
    final callsBefore = repository.fetchCalls;

    final first = viewModel.refresh();
    final second = viewModel.refresh();
    completer.complete(refreshSeed());
    await Future.wait([first, second]);

    expect(repository.fetchCalls, callsBefore + 1);
  });

  test('sesión expirada en refresh no deja error inline', () async {
    final (viewModel, repository) = await loaded();
    repository.fetchError = const SessionExpiredException();

    await viewModel.refresh();

    expect(viewModel.sessionExpired, isTrue);
    expect(viewModel.refreshError, isNull);
    expect(viewModel.notifications, isEmpty);
  });

  test('clearOnLogout descarta el error de recarga', () async {
    final (viewModel, repository) = await loaded();
    repository.fetchError = Exception('sin red');
    await viewModel.refresh();

    viewModel.clearOnLogout();

    expect(viewModel.refreshError, isNull);
  });
}
