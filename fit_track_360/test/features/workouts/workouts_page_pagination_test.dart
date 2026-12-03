import 'dart:convert';

import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/core/widgets/app_refresh_indicator.dart';
import 'package:fit_track_360/features/workouts/data/workouts_api.dart';
import 'package:fit_track_360/features/workouts/presentation/workouts_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../settings/fakes.dart' show FakeConnectivityService;
import 'fake_workouts_repository.dart';

/// AUD-07 (#267): el historial pide `?page&pageSize` y carga más al llegar
/// al final, sin perder lo cargado si la página siguiente falla.
Map<String, Object?> _session(int index) {
  final start = DateTime.utc(2026, 11, 30, 12).subtract(Duration(days: index));
  return {
    'id': 's$index',
    'userId': 'u1',
    'startedAt': start.toIso8601String(),
    'endedAt': start.add(const Duration(minutes: 30)).toIso8601String(),
    'notes': 'Sesión $index',
    'createdAt': start.toIso8601String(),
    'updatedAt': start.toIso8601String(),
    'sets': const [],
  };
}

class _PagedBackend {
  _PagedBackend(this.total);

  final int total;
  final requests = <Uri>[];
  final failingPages = <int>{};

  WorkoutsApi api() => WorkoutsApi(
    ApiClient(
      storage: FakeSessionStorage(),
      httpClient: MockClient((request) async {
        requests.add(request.url);
        final page = int.parse(request.url.queryParameters['page'] ?? '1');
        final size = int.parse(request.url.queryParameters['pageSize'] ?? '20');
        if (failingPages.contains(page)) {
          return http.Response.bytes(
            utf8.encode(jsonEncode({'message': 'falla'})),
            500,
          );
        }
        final start = (page - 1) * size;
        final end = (start + size).clamp(0, total);
        final body = {
          'items': [for (var i = start; i < end; i++) _session(i)],
          'total': total,
          'page': page,
          'pageSize': size,
        };
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }),
    ),
  );

  List<int> get pages => [
    for (final uri in requests) int.parse(uri.queryParameters['page']!),
  ];
}

Future<void> _pump(WidgetTester tester, _PagedBackend backend) async {
  await tester.pumpWidget(
    MaterialApp(
      home: WorkoutsPage(
        api: backend.api(),
        connectivityService: FakeConnectivityService(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _scrollable = find.descendant(
  of: find.byKey(const Key('workouts-scroll')),
  matching: find.byType(Scrollable),
);

/// Desplaza hasta la última sesión de la página 1 (la 19).
Future<void> _scrollToEnd(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('Sesión 19'),
    300,
    scrollable: _scrollable.first,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pide la página 1 de 20 y no carga más hasta llegar al final', (
    tester,
  ) async {
    final backend = _PagedBackend(45);
    await _pump(tester, backend);

    expect(backend.requests.single.path, '/api/v1/workouts');
    expect(backend.requests.single.queryParameters, {
      'page': '1',
      'pageSize': '${WorkoutsApi.defaultPageSize}',
    });
    expect(find.byType(WorkoutHistoryCard), findsWidgets);
  });

  testWidgets('al desplazarse al final carga la página siguiente', (
    tester,
  ) async {
    final backend = _PagedBackend(45);
    await _pump(tester, backend);

    await _scrollToEnd(tester);

    expect(backend.pages, containsAllInOrder([1, 2]));
    expect(find.text('Sesión 20', skipOffstage: false), findsOneWidget);
  });

  testWidgets('«Cargar más» pide la página siguiente y desaparece al final', (
    tester,
  ) async {
    // Lista corta (pantalla alta): no hay desplazamiento, se usa el botón.
    tester.view.physicalSize = const Size(1200, 20000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = _PagedBackend(25);
    await _pump(tester, backend);
    expect(backend.pages, [1]);

    await tester.tap(find.byKey(const Key('workouts-load-more')));
    await tester.pumpAndSettle();

    // 25 sesiones: con la página 2 ya no hay más.
    expect(backend.pages, [1, 2]);
    expect(find.byKey(const Key('workouts-load-more')), findsNothing);
    expect(find.text('Sesión 24', skipOffstage: false), findsOneWidget);
  });

  testWidgets(
    'si falla la página 2 se conserva la 1 y «Reintentar» la vuelve a pedir',
    (tester) async {
      final backend = _PagedBackend(25)..failingPages.add(2);
      await _pump(tester, backend);
      await _scrollToEnd(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('workouts-load-more-error')),
        300,
        scrollable: _scrollable.first,
      );

      expect(find.byKey(const Key('workouts-load-more-error')), findsOneWidget);
      expect(find.text('Sesión 18', skipOffstage: false), findsOneWidget);
      expect(find.text('Sesión 19', skipOffstage: false), findsOneWidget);

      backend.failingPages.clear();
      await tester.ensureVisible(find.text('Reintentar'));
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('workouts-load-more-error')), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Sesión 24'),
        300,
        scrollable: _scrollable.first,
      );
      expect(backend.pages, [1, 2, 2]);
    },
  );

  testWidgets('pull-to-refresh vuelve a la página 1 sin duplicar', (
    tester,
  ) async {
    final backend = _PagedBackend(25);
    await _pump(tester, backend);
    await _scrollToEnd(tester);
    expect(backend.pages, [1, 2]);

    await tester.fling(
      find.byKey(const Key('workouts-scroll')),
      const Offset(0, 4000),
      3000,
    );
    await tester.pumpAndSettle();
    await tester.fling(
      find.byKey(const Key('workouts-scroll')),
      const Offset(0, 600),
      1500,
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppRefreshIndicator), findsOneWidget);
    expect(backend.pages, [1, 2, 1]);
    expect(find.text('Sesión 0'), findsOneWidget);

    // Tras refrescar, al bajar se vuelve a pedir la 2 sin repetir sesiones.
    await _scrollToEnd(tester);
    await tester.scrollUntilVisible(
      find.text('Sesión 24'),
      300,
      scrollable: _scrollable.first,
    );
    expect(backend.pages, [1, 2, 1, 2]);
    expect(find.text('Sesión 19', skipOffstage: false), findsOneWidget);
    expect(find.text('Sesión 20', skipOffstage: false), findsOneWidget);
  });
}
