import 'dart:async';

import 'package:fit_track_360/features/notifications/domain/push_deep_link.dart';
import 'package:fit_track_360/features/notifications/domain/push_message_source.dart';
import 'package:fit_track_360/features/notifications/presentation/push_notification_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSource implements PushMessageSource {
  final foreground = StreamController<PushPayload>.broadcast();
  final opened = StreamController<PushPayload>.broadcast();
  PushPayload? initial;
  bool initialThrows = false;

  @override
  Stream<PushPayload> get onForegroundMessage => foreground.stream;

  @override
  Stream<PushPayload> get onMessageOpenedApp => opened.stream;

  @override
  Future<PushPayload?> getInitialMessage() async {
    if (initialThrows) throw StateError('sin firebase');
    return initial;
  }
}

class _FakeNavigator implements DeepLinkNavigator {
  _FakeNavigator(this.currentLocation);

  @override
  String currentLocation;

  final visited = <String>[];

  @override
  void go(String location) {
    visited.add(location);
    currentLocation = location;
  }
}

class _FakeInbox implements PushInboxSync {
  int refreshes = 0;
  final markedRead = <String>[];
  bool throwOnMark = false;

  @override
  Future<void> refreshFromPush() async => refreshes++;

  @override
  Future<void> markReadFromPush(String id) async {
    if (throwOnMark) throw StateError('sin red');
    markedRead.add(id);
  }
}

class _Harness {
  _Harness({String location = '/app', this.session = true}) {
    navigator = _FakeNavigator(location);
    coordinator = PushNotificationCoordinator(
      source: source,
      navigator: navigator,
      inbox: inbox,
      hasSession: () async => session,
    );
  }

  final source = _FakeSource();
  final inbox = _FakeInbox();
  late final _FakeNavigator navigator;
  late final PushNotificationCoordinator coordinator;
  bool session;
}

const _reminder = PushPayload(
  notificationId: 'n-1',
  type: 'REMINDER',
  targetRoute: '/app/progreso',
  title: 'Check-in biométrico pendiente',
  body: 'Registra tus medidas',
);

void main() {
  group('primer plano (onMessage)', () {
    test('refresca badge/lista y emite el aviso no intrusivo', () async {
      final h = _Harness();
      final notices = <PushPayload>[];
      h.coordinator.onForegroundNotice = notices.add;
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      h.source.foreground.add(_reminder);
      await pumpEventQueue();

      expect(h.inbox.refreshes, 1);
      expect(notices.single.title, 'Check-in biométrico pendiente');
      expect(h.navigator.visited, isEmpty, reason: 'no navega solo');
      expect(h.inbox.markedRead, isEmpty, reason: 'no lo marca leído solo');
    });
  });

  group('apertura desde background (onMessageOpenedApp)', () {
    test('con sesión navega al destino y marca leído', () async {
      final h = _Harness();
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      h.source.opened.add(_reminder);
      await pumpEventQueue();

      expect(h.navigator.visited, ['/app/progreso']);
      expect(h.inbox.markedRead, ['n-1']);
      expect(h.coordinator.pending, isNull);
    });

    test('alias del backend se traduce a la ruta real', () async {
      final h = _Harness();
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      h.source.opened.add(const PushPayload(targetRoute: '/app/nutricion'));
      await pumpEventQueue();

      expect(h.navigator.visited, ['/app/comidas']);
    });

    test('ruta desconocida o malformada cae al centro sin lanzar', () async {
      final h = _Harness();
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      h.source.opened.add(
        const PushPayload(notificationId: 'n-2', targetRoute: 'https://x.y'),
      );
      h.source.opened.add(const PushPayload());
      await pumpEventQueue();

      expect(h.navigator.visited, [pushFallbackRoute, pushFallbackRoute]);
      expect(h.inbox.markedRead, ['n-2']);
    });

    test('si marcar leído falla, igual navega', () async {
      final h = _Harness()..inbox.throwOnMark = true;
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      h.source.opened.add(_reminder);
      await pumpEventQueue();

      expect(h.navigator.visited, ['/app/progreso']);
    });

    test('sin sesión guarda el destino y manda a login', () async {
      final h = _Harness(location: '/app', session: false);
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      h.source.opened.add(_reminder);
      await pumpEventQueue();

      expect(h.navigator.visited, ['/login']);
      expect(h.coordinator.pending?.route, '/app/progreso');
      expect(h.inbox.markedRead, isEmpty);
    });

    test('sin sesión y ya en login no vuelve a navegar', () async {
      final h = _Harness(location: '/login', session: false);
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      h.source.opened.add(_reminder);
      await pumpEventQueue();

      expect(h.navigator.visited, isEmpty);
      expect(h.coordinator.pending?.route, '/app/progreso');
    });

    test('si la sesión no se puede leer se trata como sin sesión', () async {
      final h = _Harness();
      final coordinator = PushNotificationCoordinator(
        source: h.source,
        navigator: h.navigator,
        inbox: h.inbox,
        hasSession: () async => throw StateError('storage'),
      );
      await coordinator.start();
      addTearDown(coordinator.dispose);

      h.source.opened.add(_reminder);
      await pumpEventQueue();

      expect(h.navigator.visited, ['/login']);
      expect(coordinator.pending?.route, '/app/progreso');
    });
  });

  group('arranque en frío (getInitialMessage)', () {
    test('en el splash solo guarda el destino pendiente', () async {
      final h = _Harness(location: '/splash')..source.initial = _reminder;
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      expect(h.navigator.visited, isEmpty);
      expect(h.coordinator.pending?.route, '/app/progreso');
      expect(h.coordinator.pending?.notificationId, 'n-1');
    });

    test('antes de que el router tenga ubicación también espera', () async {
      final h = _Harness(location: '')..source.initial = _reminder;
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      expect(h.navigator.visited, isEmpty);
      expect(h.coordinator.pending?.route, '/app/progreso');
    });

    test('si el splash ya terminó navega directo', () async {
      final h = _Harness(location: '/app')..source.initial = _reminder;
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      expect(h.navigator.visited, ['/app/progreso']);
      expect(h.inbox.markedRead, ['n-1']);
    });

    test('sin mensaje inicial o con error no hace nada', () async {
      final h = _Harness(location: '/splash')..source.initialThrows = true;
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      expect(h.navigator.visited, isEmpty);
      expect(h.coordinator.pending, isNull);
    });
  });

  group('destino pendiente', () {
    test('takePendingRoute lo consume una vez y marca leído', () async {
      final h = _Harness(location: '/splash')..source.initial = _reminder;
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      expect(h.coordinator.takePendingRoute(), '/app/progreso');
      await pumpEventQueue();
      expect(h.inbox.markedRead, ['n-1']);
      expect(h.coordinator.takePendingRoute(), isNull);
    });

    test('clearPending lo descarta (logout)', () async {
      final h = _Harness(location: '/splash')..source.initial = _reminder;
      await h.coordinator.start();
      addTearDown(h.coordinator.dispose);

      h.coordinator.clearPending();
      expect(h.coordinator.takePendingRoute(), isNull);
      expect(h.inbox.markedRead, isEmpty);
    });
  });

  test('dispose deja de escuchar mensajes', () async {
    final h = _Harness();
    await h.coordinator.start();
    await h.coordinator.dispose();

    h.source.foreground.add(_reminder);
    h.source.opened.add(_reminder);
    await pumpEventQueue();

    expect(h.inbox.refreshes, 0);
    expect(h.navigator.visited, isEmpty);
  });

  test('start es idempotente', () async {
    final h = _Harness();
    await h.coordinator.start();
    await h.coordinator.start();
    addTearDown(h.coordinator.dispose);

    h.source.opened.add(_reminder);
    await pumpEventQueue();

    expect(h.navigator.visited, ['/app/progreso']);
  });
}
