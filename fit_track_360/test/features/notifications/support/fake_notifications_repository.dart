import 'dart:async';

import 'package:fit_track_360/features/notifications/domain/app_notification.dart';
import 'package:fit_track_360/features/notifications/domain/notifications_repository.dart';

/// Repositorio en memoria para probar recargas, errores y reintentos.
class FakeRefreshNotificationsRepository implements NotificationsRepository {
  FakeRefreshNotificationsRepository({List<AppNotification>? seed})
    : items = List<AppNotification>.of(seed ?? const []);

  final List<AppNotification> items;
  Completer<List<AppNotification>>? fetchCompleter;
  Object? fetchError;
  int fetchCalls = 0;

  @override
  Future<List<AppNotification>> fetchNotifications({
    bool? isRead,
    AppNotificationType? type,
  }) {
    fetchCalls++;
    final completer = fetchCompleter;
    if (completer != null) return completer.future;
    if (fetchError != null) return Future.error(fetchError!);
    return Future.value(List<AppNotification>.of(items));
  }

  @override
  Future<int> fetchUnreadCount() async =>
      items.where((notification) => !notification.isRead).length;

  @override
  Future<AppNotification?> updateRead(String id, {required bool isRead}) async {
    return null;
  }

  @override
  Future<void> markAllAsRead() async {}

  @override
  Future<void> deleteNotification(String id) async {}

  @override
  Future<void> deleteAll() async {}
}

List<AppNotification> refreshSeed() {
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
      id: 'n-reminder',
      title: 'Recordatorio de entrenamiento',
      message: 'Registra tu sesión de hoy.',
      type: AppNotificationType.reminder,
      createdAt: now.subtract(const Duration(hours: 6)),
      isRead: true,
    ),
  ];
}
