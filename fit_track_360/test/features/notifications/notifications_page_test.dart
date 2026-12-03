import 'dart:async';

import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/design_system/components/glass_dialog.dart';
import 'package:fit_track_360/design_system/components/primary_button.dart';
import 'package:fit_track_360/features/notifications/domain/app_notification.dart';
import 'package:fit_track_360/features/notifications/domain/notifications_repository.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_page.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

List<AppNotification> _seed() {
  final now = DateTime.now();
  return [
    AppNotification(
      id: 'n-login',
      title: 'Nuevo inicio de sesión',
      message: 'Se inició sesión en Android.',
      type: AppNotificationType.newLogin,
      createdAt: now.subtract(const Duration(minutes: 10)),
    ),
    AppNotification(
      id: 'n-password',
      title: 'Contraseña actualizada',
      message: 'Tu contraseña se cambió correctamente.',
      type: AppNotificationType.passwordChanged,
      createdAt: now.subtract(const Duration(hours: 2)),
    ),
    AppNotification(
      id: 'n-reminder',
      title: 'Recordatorio de entrenamiento',
      message: 'Registra tu sesión de hoy.',
      type: AppNotificationType.reminder,
      createdAt: now.subtract(const Duration(hours: 6)),
      isRead: true,
    ),
  ];
}

Future<NotificationsViewModel> _pumpPage(
  WidgetTester tester, {
  List<AppNotification>? seed,
}) async {
  final viewModel = NotificationsViewModel(
    initialNotifications: seed ?? _seed(),
  );
  addTearDown(viewModel.dispose);
  await tester.pumpWidget(
    MaterialApp(home: NotificationsPage(viewModel: viewModel)),
  );
  await tester.pumpAndSettle();
  return viewModel;
}

void main() {
  testWidgets(
    'filtra por estado de lectura y omite filtros por tipo y píldora en header',
    (tester) async {
      await _pumpPage(tester);

      expect(find.text('Todos los tipos'), findsNothing);
      expect(find.text('2 sin leer'), findsNothing);
      expect(find.text('Al día'), findsNothing);

      expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
      expect(find.text('Contraseña actualizada'), findsOneWidget);
      expect(find.text('Recordatorio de entrenamiento'), findsOneWidget);

      await tester.tap(find.text('No leídas'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
      expect(find.text('Contraseña actualizada'), findsOneWidget);
      expect(find.text('Recordatorio de entrenamiento'), findsNothing);

      await tester.tap(find.text('Leídas'));
      await tester.pumpAndSettle();
      expect(find.text('Recordatorio de entrenamiento'), findsOneWidget);
      expect(find.text('Nuevo inicio de sesión'), findsNothing);

      await tester.tap(find.text('Todas'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
      expect(find.text('Contraseña actualizada'), findsOneWidget);
      expect(find.text('Recordatorio de entrenamiento'), findsOneWidget);
    },
  );

  testWidgets('tocar marca como leída; el icono alterna; marca todas leídas', (
    tester,
  ) async {
    final viewModel = await _pumpPage(tester);

    expect(
      find.byKey(const Key('notification-unread-dot-n-login')),
      findsOneWidget,
    );
    expect(viewModel.unreadCount, 2);

    await tester.tap(find.text('Nuevo inicio de sesión'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('notification-unread-dot-n-login')),
      findsNothing,
    );
    expect(viewModel.unreadCount, 1);

    // Vuelve a marcar como no leída desde el botón de acción de la tarjeta.
    await tester.tap(find.byTooltip('Marcar como no leída').first);
    await tester.pumpAndSettle();
    expect(viewModel.unreadCount, 2);

    await tester.tap(find.text('Marcar todas como leídas'));
    await tester.pumpAndSettle();

    expect(viewModel.unreadCount, 0);
    expect(find.text('Al día'), findsNothing);
    expect(
      find.byKey(const Key('notification-unread-dot-n-login')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('notification-unread-dot-n-password')),
      findsNothing,
    );
  });

  testWidgets('tocar una notificación leída no la marca como no leída', (
    tester,
  ) async {
    final viewModel = await _pumpPage(tester);
    expect(viewModel.unreadCount, 2);

    await tester.tap(find.text('Recordatorio de entrenamiento'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('notification-unread-dot-n-reminder')),
      findsNothing,
    );
    expect(
      viewModel.notifications.firstWhere((n) => n.id == 'n-reminder').isRead,
      isTrue,
    );
    expect(viewModel.unreadCount, 2);
  });

  testWidgets('tocar una notificación con destino navega a su ruta', (
    tester,
  ) async {
    final viewModel = NotificationsViewModel(
      initialNotifications: [
        AppNotification(
          id: 'n-route',
          title: 'Revisa tu progreso',
          message: 'Ya tienes métricas de la semana.',
          type: AppNotificationType.reminder,
          createdAt: DateTime.now(),
          targetRoute: '/app/progreso',
        ),
      ],
    );
    addTearDown(viewModel.dispose);
    final router = GoRouter(
      initialLocation: '/notificaciones',
      routes: [
        GoRoute(
          path: '/notificaciones',
          builder: (_, _) => NotificationsPage(viewModel: viewModel),
        ),
        GoRoute(
          path: '/app/progreso',
          builder: (_, _) => const Scaffold(body: Text('Pantalla destino')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Revisa tu progreso'));
    await tester.pumpAndSettle();

    expect(find.text('Pantalla destino'), findsOneWidget);
    expect(viewModel.unreadCount, 0);
  });

  Future<void> pumpWithRoute(WidgetTester tester, String targetRoute) async {
    final viewModel = NotificationsViewModel(
      initialNotifications: [
        AppNotification(
          id: 'n-alias',
          title: 'Entrenamiento pendiente hoy',
          message: 'Aún no registras tu sesión.',
          type: AppNotificationType.reminder,
          createdAt: DateTime.now(),
          targetRoute: targetRoute,
        ),
      ],
    );
    addTearDown(viewModel.dispose);
    final router = GoRouter(
      initialLocation: '/app/notificaciones',
      routes: [
        GoRoute(
          path: '/app/notificaciones',
          builder: (_, _) => NotificationsPage(viewModel: viewModel),
        ),
        GoRoute(
          path: '/app/entrenamientos',
          builder: (_, _) => const Scaffold(body: Text('Entrenamientos')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrenamiento pendiente hoy'));
    await tester.pumpAndSettle();
  }

  testWidgets('el alias del backend /app/entrenamiento abre la ruta real', (
    tester,
  ) async {
    await pumpWithRoute(tester, '/app/entrenamiento');
    expect(find.text('Entrenamientos'), findsOneWidget);
  });

  testWidgets('un targetRoute fuera de la whitelist no navega ni lanza', (
    tester,
  ) async {
    await pumpWithRoute(tester, '/app/admin');
    expect(tester.takeException(), isNull);
    expect(find.text('Entrenamientos'), findsNothing);
    expect(find.text('Entrenamiento pendiente hoy'), findsOneWidget);
  });

  testWidgets(
    'H-11: tarjetas, «Marcar todas como leídas» y «Eliminar todas» son botones',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final viewModel = await _pumpPage(tester);

      for (final label in ['Marcar todas como leídas', 'Eliminar todas']) {
        expect(
          tester.getSemantics(find.text(label)),
          isSemantics(
            label: label,
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
          reason: label,
        );
      }

      final card = tester.getSemantics(find.text('Nuevo inicio de sesión'));
      expect(card, isSemantics(isButton: true, hasTapAction: true));
      expect(card.label, contains('Nuevo inicio de sesión'));
      expect(card.label, contains('Sin leer'));
      // El icono de leída/no leída sigue siendo un botón propio.
      expect(
        tester.getSemantics(find.byTooltip('Marcar como leída').first),
        isSemantics(isButton: true, hasTapAction: true),
      );

      // La acción de semántica abre la tarjeta igual que el toque.
      tester.semantics.tap(
        find.semantics.byPredicate(
          (node) =>
              node.label.contains('Nuevo inicio de sesión') &&
              node.flagsCollection.isButton,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        viewModel.notifications.firstWhere((n) => n.id == 'n-login').isRead,
        isTrue,
      );

      await viewModel.markAllAsRead();
      await tester.pumpAndSettle();
      // Sin pendientes queda deshabilitado, pero sigue siendo botón.
      expect(
        tester.getSemantics(find.text('Marcar todas como leídas')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      semantics.dispose();
    },
  );

  testWidgets('muestra confirmación al marcar todas como leídas', (
    tester,
  ) async {
    await _pumpPage(tester);

    await tester.tap(find.text('Marcar todas como leídas'));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text(notificationsMarkedAllReadMessage), findsOneWidget);
  });

  testWidgets('el estado vacío de Leídas usa copy coherente con el filtro', (
    tester,
  ) async {
    final seed = _seed().where((n) => !n.isRead).toList();
    await _pumpPage(tester, seed: seed);

    await tester.tap(find.text('Leídas'));
    await tester.pumpAndSettle();

    expect(find.text('Sin notificaciones leídas'), findsOneWidget);
    expect(find.textContaining('filtros'), findsNothing);
    expect(find.text('Ver todas'), findsOneWidget);
  });

  testWidgets('elimina una notificación con gesto Dismissible', (tester) async {
    final viewModel = await _pumpPage(tester);

    expect(find.byType(Dismissible), findsNWidgets(3));

    await tester.drag(
      find.byKey(const ValueKey('n-login')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nuevo inicio de sesión'), findsNothing);
    expect(viewModel.notifications.map((n) => n.id), [
      'n-password',
      'n-reminder',
    ]);
  });

  testWidgets('muestra estado vacío diferenciado por filtro y limpia filtros', (
    tester,
  ) async {
    await _pumpPage(tester);

    await tester.tap(find.text('Marcar todas como leídas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No leídas'));
    await tester.pumpAndSettle();

    expect(find.text('Estás al día'), findsOneWidget);
    expect(find.text('No tienes notificaciones sin leer.'), findsOneWidget);
    expect(find.text('Sin notificaciones'), findsNothing);
    // La UI solo expone el filtro por estado: el copy no menciona otros.
    expect(find.textContaining('filtros'), findsNothing);

    await tester.tap(find.text('Ver todas'));
    await tester.pumpAndSettle();

    expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
    expect(find.text('Recordatorio de entrenamiento'), findsOneWidget);
  });

  testWidgets('botón Eliminar todas vacía la lista y muestra estado vacío', (
    tester,
  ) async {
    final viewModel = await _pumpPage(tester);

    await tester.tap(find.byKey(const Key('notifications-delete-all')));
    await tester.pumpAndSettle();
    // UX-07: confirma en el diálogo antes de borrar.
    await tester.tap(find.byKey(const Key('notifications-delete-all-confirm')));
    await tester.pumpAndSettle();

    expect(viewModel.isEmpty, isTrue);
    expect(find.text('Sin notificaciones'), findsOneWidget);
    expect(find.text('Sin resultados con este filtro'), findsNothing);
  });

  testWidgets('«Eliminar todas» no borra nada sin confirmar (UX-07)', (
    tester,
  ) async {
    final viewModel = await _pumpPage(tester);
    final before = viewModel.notifications.length;
    expect(before, greaterThan(0));

    await tester.tap(find.byKey(const Key('notifications-delete-all')));
    await tester.pumpAndSettle();

    expect(find.text('¿Eliminar todas las notificaciones?'), findsOneWidget);
    expect(viewModel.notifications, hasLength(before));
    // QA-03: diálogo glass del DS con botón rojo, no AlertDialog Material.
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(GlassDialog), findsOneWidget);
    final confirm = tester.widget<PrimaryButton>(
      find.byKey(const Key('notifications-delete-all-confirm')),
    );
    expect(confirm.variant, PrimaryButtonVariant.destructive);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(find.text('¿Eliminar todas las notificaciones?'), findsNothing);
    expect(viewModel.notifications, hasLength(before));
    expect(find.text('Sin notificaciones'), findsNothing);
  });

  testWidgets('no desborda en ancho móvil de 360dp', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _pumpPage(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Notificaciones'), findsOneWidget);
    expect(find.text('Eliminar todas'), findsOneWidget);
  });

  group('estados remotos y mutaciones (W13-6)', () {
    testWidgets(
      'estado AsyncLoading muestra CircularProgressIndicator y luego carga',
      (tester) async {
        final completer = Completer<List<AppNotification>>();
        final repository = _FakeNotificationsRepository()
          ..fetchCompleter = completer;
        final viewModel = NotificationsViewModel(repository: repository);
        addTearDown(viewModel.dispose);

        await tester.pumpWidget(
          MaterialApp(home: NotificationsPage(viewModel: viewModel)),
        );
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(repository.fetchCalls, 1);

        completer.complete(_seed());
        await tester.pumpAndSettle();

        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
      },
    );

    testWidgets(
      'estado AsyncError muestra mensaje y pulsar Reintentar invoca load',
      (tester) async {
        final repository = _FakeNotificationsRepository(seed: _seed())
          ..fetchError = Exception('sin red');
        final viewModel = NotificationsViewModel(repository: repository);
        addTearDown(viewModel.dispose);

        await tester.pumpWidget(
          MaterialApp(home: NotificationsPage(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        expect(repository.fetchCalls, 1);
        expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
        expect(
          find.text('No se pudieron cargar tus notificaciones'),
          findsOneWidget,
        );
        expect(find.text(apiNetworkErrorMessage), findsOneWidget);
        expect(find.text('Reintentar'), findsOneWidget);

        repository.fetchError = null;
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();

        expect(repository.fetchCalls, 2);
        expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
      },
    );

    testWidgets(
      'fallo al marcar como leída revierte el estado de la tarjeta y muestra SnackBar',
      (tester) async {
        final repository = _FakeNotificationsRepository(seed: _seed())
          ..updateError = Exception('sin red');
        final viewModel = NotificationsViewModel(repository: repository);
        addTearDown(viewModel.dispose);

        await tester.pumpWidget(
          MaterialApp(home: NotificationsPage(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('notification-unread-dot-n-login')),
          findsOneWidget,
        );
        expect(viewModel.unreadCount, 2);

        await tester.tap(find.text('Nuevo inicio de sesión'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('notification-unread-dot-n-login')),
          findsOneWidget,
        );
        expect(viewModel.unreadCount, 2);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text(notificationMutationErrorMessage), findsOneWidget);
        expect(viewModel.mutationError, isNull);
      },
    );

    testWidgets(
      'fallo en deleteNotification revierte la tarjeta y muestra SnackBar',
      (tester) async {
        final repository = _FakeNotificationsRepository(seed: _seed())
          ..deleteError = Exception('sin red');
        final viewModel = NotificationsViewModel(repository: repository);
        addTearDown(viewModel.dispose);

        await tester.pumpWidget(
          MaterialApp(home: NotificationsPage(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        await tester.drag(
          find.byKey(const ValueKey('n-login')),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();
        // El borrado remoto se ejecuta al cerrarse el aviso de «Deshacer».
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
        expect(viewModel.notifications.map((n) => n.id), [
          'n-login',
          'n-password',
          'n-reminder',
        ]);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text(notificationMutationErrorMessage), findsOneWidget);
        expect(viewModel.mutationError, isNull);
      },
    );

    testWidgets(
      'deslizar muestra «Deshacer» y lo restaura sin borrar en el API',
      (tester) async {
        final repository = _FakeNotificationsRepository(seed: _seed());
        final viewModel = NotificationsViewModel(repository: repository);
        addTearDown(viewModel.dispose);
        await tester.pumpWidget(
          MaterialApp(home: NotificationsPage(viewModel: viewModel)),
        );
        await tester.pumpAndSettle();

        await tester.drag(
          find.byKey(const ValueKey('n-login')),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nuevo inicio de sesión'), findsNothing);
        expect(find.text(notificationDeletedMessage), findsOneWidget);
        expect(find.widgetWithText(SnackBarAction, 'Deshacer'), findsOneWidget);

        await tester.tap(find.widgetWithText(SnackBarAction, 'Deshacer'));
        await tester.pumpAndSettle();

        expect(find.text('Nuevo inicio de sesión'), findsOneWidget);
        expect(viewModel.notifications.map((n) => n.id), [
          'n-login',
          'n-password',
          'n-reminder',
        ]);
        expect(repository.deleteCalls, isEmpty);
      },
    );

    testWidgets('si no se deshace, borra en el API al cerrarse el aviso', (
      tester,
    ) async {
      final repository = _FakeNotificationsRepository(seed: _seed());
      final viewModel = NotificationsViewModel(repository: repository);
      addTearDown(viewModel.dispose);
      await tester.pumpWidget(
        MaterialApp(home: NotificationsPage(viewModel: viewModel)),
      );
      await tester.pumpAndSettle();

      await tester.drag(
        find.byKey(const ValueKey('n-login')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      expect(repository.deleteCalls, isEmpty);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(find.text(notificationDeletedMessage), findsNothing);
      expect(repository.deleteCalls, ['n-login']);
      expect(find.text('Nuevo inicio de sesión'), findsNothing);
    });

    testWidgets('borrar otra notificación confirma el borrado anterior', (
      tester,
    ) async {
      final repository = _FakeNotificationsRepository(seed: _seed());
      final viewModel = NotificationsViewModel(repository: repository);
      addTearDown(viewModel.dispose);
      await tester.pumpWidget(
        MaterialApp(home: NotificationsPage(viewModel: viewModel)),
      );
      await tester.pumpAndSettle();

      await tester.drag(
        find.byKey(const ValueKey('n-login')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('n-password')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();

      expect(repository.deleteCalls, ['n-login']);
      expect(find.text(notificationDeletedMessage), findsOneWidget);
    });
  });
}

class _FakeNotificationsRepository implements NotificationsRepository {
  _FakeNotificationsRepository({List<AppNotification>? seed})
    : _items = List<AppNotification>.of(seed ?? const []);

  final List<AppNotification> _items;
  Completer<List<AppNotification>>? fetchCompleter;
  Object? fetchError;
  Object? updateError;
  Object? deleteError;
  int fetchCalls = 0;
  final List<String> deleteCalls = [];

  @override
  Future<List<AppNotification>> fetchNotifications({
    bool? isRead,
    AppNotificationType? type,
  }) {
    fetchCalls++;
    final completer = fetchCompleter;
    if (completer != null) return completer.future;
    if (fetchError != null) return Future.error(fetchError!);
    return Future.value(List<AppNotification>.unmodifiable(_items));
  }

  @override
  Future<int> fetchUnreadCount() =>
      Future.value(_items.where((item) => !item.isRead).length);

  @override
  Future<AppNotification?> updateRead(String id, {required bool isRead}) {
    if (updateError != null) return Future.error(updateError!);
    AppNotification? updated;
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].id != id) continue;
      updated = _items[i].copyWith(isRead: isRead, clearReadAt: !isRead);
      _items[i] = updated;
    }
    return Future.value(updated);
  }

  @override
  Future<void> markAllAsRead() async {
    for (var i = 0; i < _items.length; i++) {
      _items[i] = _items[i].copyWith(isRead: true);
    }
  }

  @override
  Future<void> deleteNotification(String id) {
    deleteCalls.add(id);
    if (deleteError != null) return Future.error(deleteError!);
    _items.removeWhere((item) => item.id == id);
    return Future<void>.value();
  }

  @override
  Future<void> deleteAll() async => _items.clear();
}
