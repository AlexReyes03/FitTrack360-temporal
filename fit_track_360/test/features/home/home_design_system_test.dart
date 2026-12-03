import 'dart:math' as math;

import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/glass_surface.dart';
import 'package:fit_track_360/design_system/components/primary_button.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/design_system/tokens/tokens.dart';
import 'package:fit_track_360/features/home/presentation/widgets/dashboard_block_shell.dart';
import 'package:fit_track_360/features/home/presentation/widgets/dashboard_nutrition_card.dart';
import 'package:fit_track_360/features/home/presentation/widgets/home_dashboard_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Inicio con el design system (UX fase B: #221, #223, #225 y #226).
Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  );
}

Widget _block(DashboardBlockStatus status, {VoidCallback? onAction}) {
  return DashboardBlockShell(
    title: 'Bloque',
    icon: Icons.inbox_outlined,
    status: status,
    loadingMessage: 'Cargando bloque…',
    emptyTitle: 'Sin registros hoy',
    emptyMessage: 'Sin datos.',
    errorMessage: 'No pudimos cargar el bloque.',
    onRetry: onAction,
    emptyActionLabel: 'Registrar',
    onEmptyAction: onAction,
    child: const Text('Contenido'),
  );
}

Future<void> _expectTapTargets(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

double _luminance(Color color) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Peor fondo de un texto de Inicio: un tile con relleno blanco 8 % dentro de
/// una tarjeta glass (relleno más claro de GlassSurface sobre `bgMid`).
final Color _worstBackground = Color.alphaBlend(
  AppColors.neutralFill,
  Color.alphaBlend(AppColors.glassSurfaceTop, AppColors.bgMid),
);

void main() {
  group('estados remotos de cada bloque (UX-03)', () {
    testWidgets('carga: RemoteLoadingView compacta, sin spinner propio', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_wrap(_block(DashboardBlockStatus.loading)));

      final view = tester.widget<RemoteLoadingView>(
        find.byType(RemoteLoadingView),
      );
      expect(view.compact, isTrue);
      expect(view.message, 'Cargando bloque…');
      expect(find.text('Contenido'), findsNothing);
      // El único indicador es el del componente común.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(RemoteLoadingIndicator),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('Cargando bloque…')), findsWidgets);
      handle.dispose();
    });

    testWidgets('vacío: RemoteEmptyView compacta con su acción', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(_block(DashboardBlockStatus.empty, onAction: () => taps++)),
      );

      final view = tester.widget<RemoteEmptyView>(find.byType(RemoteEmptyView));
      expect(view.compact, isTrue);
      expect(find.text('Sin registros hoy'), findsOneWidget);
      expect(find.text('Sin datos.'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Registrar'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);

      await tester.tap(find.text('Registrar'));
      expect(taps, 1);
      await _expectTapTargets(tester);
    });

    testWidgets('error: RemoteErrorView compacta con «Reintentar» de 48 dp', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _wrap(_block(DashboardBlockStatus.error, onAction: () => taps++)),
      );

      final view = tester.widget<RemoteErrorView>(find.byType(RemoteErrorView));
      expect(view.compact, isTrue);
      expect(find.text('No pudimos cargar el bloque.'), findsOneWidget);
      final retry = find.widgetWithText(SecondaryButton, 'Reintentar');
      expect(retry, findsOneWidget);
      expect(tester.getSize(retry).height, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(retry),
        matchesSemantics(
          label: 'Reintentar',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );

      await tester.tap(retry);
      expect(taps, 1);
      await _expectTapTargets(tester);
      handle.dispose();
    });

    testWidgets('el título del bloque se conserva en todos los estados', (
      tester,
    ) async {
      for (final status in DashboardBlockStatus.values) {
        await tester.pumpWidget(_wrap(_block(status, onAction: () {})));
        expect(find.text('Bloque'), findsOneWidget, reason: '$status');
      }
    });
  });

  group('tokens en Inicio (UX-01)', () {
    testWidgets('las tarjetas usan AppSpacing.cardPadding', (tester) async {
      await tester.pumpWidget(_wrap(const HomeDashboardContent()));

      final cards = tester
          .widgetList<GlassSurface>(find.byType(GlassSurface))
          .toList();
      // Saludo + accesos + nutrición + sesión + métrica + pasos.
      expect(cards, hasLength(6));
      for (final card in cards) {
        expect(card.padding, const EdgeInsets.all(AppSpacing.cardPadding));
      }
    });

    testWidgets('las tarjetas se separan con AppSpacing.sectionGap', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const HomeDashboardContent()));

      final greeting = tester.getRect(find.byType(GlassSurface).first);
      final quick = tester.getRect(find.byType(GlassSurface).at(1));
      expect(quick.top - greeting.bottom, AppSpacing.sectionGap);
    });
  });

  group('copy del glosario (UX-05)', () {
    Future<void> pumpNutrition(
      WidgetTester tester, {
      required int consumed,
      required int target,
    }) {
      return tester.pumpWidget(
        _wrap(
          DashboardNutritionCard(
            data: DashboardNutritionData(
              consumedKcal: consumed,
              targetKcal: target,
              proteinGrams: 0,
              proteinTargetGrams: 0,
              carbsGrams: 0,
              carbsTargetGrams: 0,
              fatGrams: 0,
              fatTargetGrams: 0,
            ),
          ),
        ),
      );
    }

    testWidgets('lo que falta usa separador de miles', (tester) async {
      await pumpNutrition(tester, consumed: 300, target: 2000);
      expect(find.text('300'), findsOneWidget);
      expect(find.text('/ 2,000 kcal'), findsOneWidget);
      expect(find.text('Restan 1,700 kcal'), findsOneWidget);
    });

    testWidgets('al llegar a la meta dice «Meta alcanzada»', (tester) async {
      await pumpNutrition(tester, consumed: 2000, target: 2000);
      expect(find.text('Meta alcanzada'), findsOneWidget);
      expect(find.textContaining('Restan 0'), findsNothing);
    });

    testWidgets('al pasarse de la meta no dice «Restan 0 kcal»', (
      tester,
    ) async {
      await pumpNutrition(tester, consumed: 2250, target: 2000);
      expect(find.text('2,250'), findsOneWidget);
      expect(find.text('Excedes la meta por 250 kcal'), findsOneWidget);
      expect(find.textContaining('Restan'), findsNothing);
    });

    testWidgets('sin meta no inventa lo que falta', (tester) async {
      await pumpNutrition(tester, consumed: 500, target: 0);
      expect(find.textContaining('Restan'), findsNothing);
      expect(find.textContaining('Excedes'), findsNothing);
      expect(find.text('Meta alcanzada'), findsNothing);
    });

    testWidgets('el acceso rápido dice «Foto de progreso»', (tester) async {
      await tester.pumpWidget(_wrap(const HomeDashboardContent()));
      expect(find.text('Foto de progreso'), findsOneWidget);
      expect(find.text('Foto progreso'), findsNothing);
    });
  });

  group('accesibilidad (UX-06)', () {
    testWidgets('lo interactivo de Inicio es botón y mide al menos 48 dp', (
      tester,
    ) async {
      // Alto suficiente para que todo Inicio quede en pantalla.
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          HomeDashboardContent(
            onOpenMeals: () {},
            onOpenWorkout: () {},
            onOpenPhoto: () {},
            onOpenProgress: () {},
          ),
        ),
      );

      for (final label in [
        'Entrenar',
        'Comida',
        'Foto de progreso',
        'Ver diario',
        'Abrir entrenamiento',
      ]) {
        final node = tester.getSemantics(find.bySemanticsLabel(label));
        expect(
          node,
          matchesSemantics(
            label: label,
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
          reason: label,
        );
      }
      await _expectTapTargets(tester);
      handle.dispose();
    });

    testWidgets('las acciones de pasos son botones de 48 dp', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          HomeDashboardContent(
            stepsUnavailable: true,
            stepsCanOpenSettings: true,
            onRetrySteps: () {},
            onOpenStepsSettings: () {},
          ),
        ),
      );

      for (final label in ['Reintentar', 'Abrir ajustes']) {
        final button = find.widgetWithText(SecondaryButton, label);
        expect(button, findsOneWidget, reason: label);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      }
      await _expectTapTargets(tester);
      handle.dispose();
    });

    testWidgets('el permiso de pasos ofrece un botón de 48 dp', (tester) async {
      await tester.pumpWidget(
        _wrap(
          HomeDashboardContent(stepsNeedPermission: true, onEnableSteps: () {}),
        ),
      );

      final button = find.widgetWithText(SecondaryButton, 'Mostrar mis pasos');
      expect(button, findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    });

    testWidgets('los textos informativos tienen contraste >= 4.5:1', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(HomeDashboardContent(onOpenMeals: () {}, onOpenWorkout: () {})),
      );

      final texts = tester.widgetList<RichText>(
        find.descendant(
          of: find.byType(HomeDashboardContent),
          matching: find.byType(RichText),
        ),
      );
      var checked = 0;
      for (final text in texts) {
        final color = text.text.style?.color;
        if (color == null || color.a == 0) continue;
        // Glifos de íconos: no son texto informativo.
        if (text.text.style?.fontFamily == 'MaterialIcons') continue;
        checked++;
        expect(
          _contrast(color, _worstBackground),
          greaterThanOrEqualTo(4.5),
          reason: '«${text.text.toPlainText()}» con $color',
        );
      }
      expect(checked, greaterThan(20));
    });
  });
}
