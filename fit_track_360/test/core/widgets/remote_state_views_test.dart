import 'package:fit_track_360/core/async_state.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/glass_surface.dart';
import 'package:fit_track_360/design_system/components/primary_button.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/design_system/components/status_banner.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/design_system/tokens/app_radii.dart';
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

  group('UX-03: contrato visual unificado', () {
    testWidgets('loading, empty y error comparten el radio AppRadii.state', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const RemoteLoadingView()));
      expect(
        tester.widget<GlassSurface>(find.byType(GlassSurface)).radius,
        AppRadii.state,
      );

      await tester.pumpWidget(_wrap(const RemoteEmptyView()));
      expect(
        tester.widget<GlassSurface>(find.byType(GlassSurface)).radius,
        AppRadii.state,
      );

      await tester.pumpWidget(_wrap(RemoteErrorView(onRetry: () {})));
      expect(
        tester.widget<StatusBanner>(find.byType(StatusBanner)).radius,
        AppRadii.state,
      );
      expect(AppRadii.state, AppRadii.card);
    });

    testWidgets('RemoteLoadingIndicator es el único spinner monocromo', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const RemoteLoadingIndicator()));
      final spinner = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(spinner.color, AppColors.accentWhite);
      expect(
        find.bySemanticsLabel('Cargando'),
        findsOneWidget,
        reason: 'el indicador suelto se anuncia a lectores de pantalla',
      );

      await tester.pumpWidget(_wrap(const RemoteLoadingView()));
      expect(find.byType(RemoteLoadingIndicator), findsOneWidget);
    });

    testWidgets('variante compacta de error usa Reintentar compacto a la '
        'derecha', (tester) async {
      var retried = 0;
      await tester.pumpWidget(
        _wrap(
          RemoteErrorView(
            compact: true,
            title: 'No se pudo actualizar',
            message: 'Mostramos lo último que cargamos.',
            onRetry: () => retried++,
          ),
        ),
      );

      final banner = tester.widget<StatusBanner>(find.byType(StatusBanner));
      expect(banner.action, isNull);
      expect(banner.trailing, isA<SecondaryButton>());
      expect(find.byType(PrimaryButton), findsNothing);

      await tester.tap(find.text('Reintentar'));
      await tester.pump();
      expect(retried, 1);
    });

    testWidgets('variantes compactas de loading y empty reducen el relleno', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(const RemoteLoadingView(compact: true, message: 'Sección')),
      );
      expect(
        tester.widget<GlassSurface>(find.byType(GlassSurface)).padding,
        const EdgeInsets.all(16),
      );

      await tester.pumpWidget(
        _wrap(const RemoteEmptyView(compact: true, title: 'Sin datos')),
      );
      expect(
        tester.widget<GlassSurface>(find.byType(GlassSurface)).padding,
        const EdgeInsets.all(16),
      );
    });

    testWidgets('AsyncStateView propaga compact a las vistas por defecto', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          AsyncStateView<String>(
            state: AsyncError<String>(Exception('x')),
            compact: true,
            onRetry: () {},
            dataBuilder: Text.new,
          ),
        ),
      );
      expect(
        tester.widget<RemoteErrorView>(find.byType(RemoteErrorView)).compact,
        isTrue,
      );
    });
  });
}
