import 'package:fit_track_360/core/session_storage.dart';
import 'package:fit_track_360/features/auth/data/logout_service.dart';
import 'package:fit_track_360/features/progress/data/progress_photo_session_store.dart';
import 'package:fit_track_360/features/progress/domain/progress_photo_meta.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../settings/fakes.dart';

ProgressPhotoMeta _meta(String id) => ProgressPhotoMeta(
  id: id,
  mimeType: 'image/jpeg',
  sizeBytes: 12,
  width: 1,
  height: 1,
  createdAt: DateTime.utc(2026, 11, 19),
);

void main() {
  test('se limpia cuando la señal de sesión se invalida', () {
    final signal = ValueNotifier<int>(0);
    final store = ProgressPhotoSessionStore(sessionInvalidations: signal);
    addTearDown(store.dispose);
    store.add(_meta('ph-1'));

    signal.value++;

    expect(store.photos, isEmpty);
  });

  test('tras dispose deja de escuchar la señal de sesión', () {
    final signal = ValueNotifier<int>(0);
    final store = ProgressPhotoSessionStore(sessionInvalidations: signal);
    store.dispose();

    expect(() => signal.value++, returnsNormally);
  });

  test('el registro global se vacía al cerrar sesión para no mostrar fotos a '
      'otra cuenta', () async {
    final store = ProgressPhotoSessionStore.instance;
    addTearDown(store.clear);
    store.add(_meta('ph-cuenta-a'));

    await LogoutService(
      storage: FakeSessionStorage(),
      revoke: ({required idToken}) async {},
    ).logout();

    expect(store.photos, isEmpty);
  });

  test('el registro global escucha la señal de sesión de la app', () {
    final store = ProgressPhotoSessionStore.instance;
    addTearDown(store.clear);
    store.add(_meta('ph-1'));

    notifySessionCleared();

    expect(store.photos, isEmpty);
  });
}
