import 'dart:async';

import 'package:fit_track_360/app/app.dart';
import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/features/notifications/data/push_device_lifecycle_service.dart';
import 'package:fit_track_360/features/notifications/domain/push_deep_link.dart';
import 'package:fit_track_360/features/notifications/domain/push_message_source.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyStorage implements SessionStorage {
  @override
  Future<String?> readAccessToken({bool forceRefresh = false}) async => null;

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> clear() async {}
}

class _Source implements PushMessageSource {
  final foreground = StreamController<PushPayload>.broadcast();

  @override
  Stream<PushPayload> get onForegroundMessage => foreground.stream;

  @override
  Stream<PushPayload> get onMessageOpenedApp => const Stream.empty();

  @override
  Future<PushPayload?> getInitialMessage() async => null;
}

class _NoopPushDevice implements PushDeviceLifecycle {
  @override
  Future<void> syncForActiveSession({
    required bool notificationsEnabled,
    bool requestPermissionIfNeeded = false,
  }) async {}

  @override
  Future<void> deactivateAndRevoke() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('el aviso push en primer plano usa showAppSnackBar del DS', (
    tester,
  ) async {
    final previousStorage = appSessionStorage;
    appSessionStorage = _EmptyStorage();
    addTearDown(() => appSessionStorage = previousStorage);

    final viewModel = NotificationsViewModel();
    addTearDown(viewModel.dispose);
    final source = _Source();
    addTearDown(source.foreground.close);

    await tester.pumpWidget(
      FitTrackApp(
        notifications: viewModel,
        pushDeviceService: _NoopPushDevice(),
        pushMessageSource: source,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    source.foreground.add(
      const PushPayload(title: 'Meta cumplida', targetRoute: '/notifications'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // La clave la pone showAppSnackBar (variante neutral del DS).
    final snackFinder = find.byKey(const ValueKey('app-snack-bar-neutral'));
    expect(snackFinder, findsOneWidget);
    final snack = tester.widget<SnackBar>(snackFinder);
    expect(snack.persist, isFalse);
    expect(snack.backgroundColor, isNull, reason: 'el fondo viene del tema');
    expect(snack.action!.label, 'Ver');

    final text = tester.widget<Text>(find.text('Meta cumplida'));
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
