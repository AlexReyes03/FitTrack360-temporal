import 'dart:async';

import 'package:fit_track_360/core/widgets/app_refresh_indicator.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('usa los colores monocromos del DS', (tester) async {
    await tester.pumpWidget(
      _wrap(
        AppRefreshIndicator(
          onRefresh: () async {},
          child: ListView(children: const [Text('Elemento')]),
        ),
      ),
    );

    final indicator = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    expect(indicator.color, AppColors.accentWhite);
    expect(indicator.backgroundColor, AppColors.bgMid);
    expect(indicator.semanticsLabel, 'Actualizar');
  });

  testWidgets('arrastrar hacia abajo una lista llama a onRefresh', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      _wrap(
        AppRefreshIndicator(
          onRefresh: () async => refreshes++,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [Text('Elemento')],
          ),
        ),
      ),
    );

    await tester.fling(find.text('Elemento'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(refreshes, 1);
  });

  testWidgets('PullToRefreshFill permite refrescar un estado no desplazable '
      'y lo centra en la pantalla', (tester) async {
    final completer = Completer<void>();
    var refreshes = 0;
    await tester.pumpWidget(
      _wrap(
        AppRefreshIndicator(
          onRefresh: () {
            refreshes++;
            return completer.future;
          },
          child: const PullToRefreshFill(child: Text('Sin datos')),
        ),
      ),
    );

    final screen = tester.getSize(find.byType(Scaffold));
    final center = tester.getCenter(find.text('Sin datos'));
    expect(center.dy, closeTo(screen.height / 2, 1));

    await tester.fling(find.text('Sin datos'), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(refreshes, 1);

    completer.complete();
    await tester.pumpAndSettle();
  });
}
