import 'package:fit_track_360/core/async_state.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/design_system/tokens/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

void main() {
  testWidgets('RemoteLoadingView muestra mensaje e indicador de carga', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const RemoteLoadingView(message: 'Cargando entrenos...')),
    );

    expect(find.text('Cargando entrenos...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('RemoteEmptyView muestra copy y ejecuta CTA opcional', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(
        RemoteEmptyView(
          title: 'Sin comidas',
          message: 'Registra tu primera comida.',
          actionLabel: 'Agregar',
          onAction: () => tapped = true,
        ),
      ),
    );

    expect(find.text('Sin comidas'), findsOneWidget);
    expect(find.text('Registra tu primera comida.'), findsOneWidget);

    await tester.tap(find.text('Agregar'));
    await tester.pump();
    expect(tapped, isTrue);
  });

  testWidgets('RemoteErrorView muestra error y ejecuta onRetry', (
    tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      _wrap(
        RemoteErrorView(
          title: 'Error de carga',
          message: 'Intenta de nuevo.',
          onRetry: () => retried = true,
        ),
      ),
    );

    expect(find.text('Error de carga'), findsOneWidget);
    expect(find.text('Intenta de nuevo.'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    expect(retried, isTrue);
  });

  testWidgets('AsyncStateView resuelve loading, data, empty y error', (
    tester,
  ) async {
    var retried = false;

    await tester.pumpWidget(
      _wrap(
        AsyncStateView<String>(
          state: const AsyncLoading<String>(),
          loadingMessage: 'Cargando datos',
          dataBuilder: Text.new,
        ),
      ),
    );
    expect(find.text('Cargando datos'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        AsyncStateView<String>(
          state: const AsyncData<String>('Listo'),
          dataBuilder: Text.new,
        ),
      ),
    );
    expect(find.text('Listo'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        AsyncStateView<String>(
          state: const AsyncEmpty<String>(),
          emptyTitle: 'Nada por aquí',
          dataBuilder: Text.new,
        ),
      ),
    );
    expect(find.text('Nada por aquí'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        AsyncStateView<String>(
          state: AsyncError<String>(Exception('fallo')),
          errorTitle: 'Falló la carga',
          onRetry: () => retried = true,
          dataBuilder: Text.new,
        ),
      ),
    );
    expect(find.text('Falló la carga'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    expect(retried, isTrue);
  });

  testWidgets('RemoteLoadingView usa roles de tipografía y tokens skeleton', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const RemoteLoadingView(message: 'Carga')));

    final style = tester.widget<Text>(find.text('Carga')).style!;
    expect(style.fontSize, AppTypography.cardTitle.fontSize);
    expect(style.color, AppColors.textPrimary);

    final blocks = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.shape == BoxShape.rectangle && d.border != null)
        .toList();
    expect(blocks, isNotEmpty);
    for (final block in blocks) {
      expect(block.color, AppColors.skeletonFill);
      expect((block.border! as Border).top.color, AppColors.glassDivider);
    }
  });

  testWidgets('RemoteEmptyView usa emptyStateTitle, body y skeletonFill', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const RemoteEmptyView(title: 'Vacío', message: 'Nada aún')),
    );

    expect(
      tester.widget<Text>(find.text('Vacío')).style,
      AppTypography.emptyStateTitle,
    );
    final body = tester.widget<Text>(find.text('Nada aún')).style!;
    expect(body.fontSize, AppTypography.body.fontSize);
    expect(body.color, AppColors.textSecondary);

    final well = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .singleWhere((d) => d.shape == BoxShape.circle);
    expect(well.color, AppColors.skeletonFill);
  });
}
