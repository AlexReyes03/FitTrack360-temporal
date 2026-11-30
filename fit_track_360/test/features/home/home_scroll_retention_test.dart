import 'dart:async';

import 'package:fit_track_360/features/home/presentation/home_shell_page.dart';
import 'package:fit_track_360/features/home/presentation/widgets/glass_bottom_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/home_shell_harness.dart';

/// Regresión de #252: Inicio conserva la posición de scroll al cambiar de
/// pestaña y volver, también mientras se refresca el resumen.
Finder _homeScrollable() => find
    .descendant(
      of: find.byType(HomeShellPage),
      matching: find.byType(Scrollable),
    )
    .first;

double _offset(WidgetTester tester) =>
    tester.state<ScrollableState>(_homeScrollable()).position.pixels;

Future<void> _scrollHome(WidgetTester tester, double by) async {
  await tester.drag(_homeScrollable(), Offset(0, -by));
  await tester.pumpAndSettle();
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(GlassBottomNavBar),
      matching: find.text(label),
    ),
  );
}

void main() {
  testWidgets('al volver a Inicio conserva el offset tras refrescar', (
    tester,
  ) async {
    await pumpHomeShell(tester, dashboard: (_) async => dashboardResponse());
    await _scrollHome(tester, 230);
    final before = _offset(tester);
    expect(before, greaterThan(100));

    for (final tab in const ['Comidas', 'Entrenos', 'Perfil']) {
      await _tapTab(tester, tab);
      await tester.pumpAndSettle();
      await _tapTab(tester, 'Inicio');
      await tester.pumpAndSettle();
      expect(_offset(tester), before, reason: 'volviendo desde $tab');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('conserva el offset mientras el resumen se refresca', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    await pumpHomeShell(
      tester,
      dashboard: (call) =>
          call == 1 ? Future.value(dashboardResponse()) : pending.future,
    );
    await _scrollHome(tester, 230);
    final before = _offset(tester);

    await _tapTab(tester, 'Comidas');
    await tester.pumpAndSettle();
    await _tapTab(tester, 'Inicio');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_offset(tester), before, reason: 'con la recarga en curso');

    pending.complete(dashboardResponse());
    await tester.pumpAndSettle();
    expect(_offset(tester), before, reason: 'al terminar la recarga');
  });

  testWidgets('un bloque en error que vuelve a cargar no sube la vista', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    await pumpHomeShell(
      tester,
      dashboard: (call) =>
          call == 1 ? Future.value(http.Response('{}', 500)) : pending.future,
    );
    await _scrollHome(tester, 400);
    final before = _offset(tester);
    expect(before, greaterThan(100));

    await _tapTab(tester, 'Comidas');
    await tester.pumpAndSettle();
    await _tapTab(tester, 'Inicio');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_offset(tester), before, reason: 'con los bloques cargando');

    pending.complete(dashboardResponse());
    await tester.pumpAndSettle();
    expect(_offset(tester), before, reason: 'al recibir los datos');
  });

  testWidgets('el scroll de Inicio guarda su offset en PageStorage', (
    tester,
  ) async {
    await pumpHomeShell(tester, dashboard: (_) async => dashboardResponse());
    await _scrollHome(tester, 230);
    final before = _offset(tester);

    final context = tester.element(_homeScrollable());
    expect(
      PageStorage.maybeOf(context)?.readState(context),
      before,
      reason: 'si el Scrollable se vuelve a crear, recupera la posición',
    );
  });
}
