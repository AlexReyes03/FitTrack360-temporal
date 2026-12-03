// UX fase B (P5): Notificaciones con los componentes y tokens del DS.
//
// Cubre #222/#284 (PageHeader con «Volver» anunciado una vez), #226 (áreas
// táctiles de 48 dp, semántica de botón y contraste >= 4.5:1 en avisos
// leídos) y el aviso de «Deshacer» con `showAppSnackBar`.
import 'dart:math' as math;

import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/features/notifications/domain/app_notification.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_page.dart';
import 'package:fit_track_360/features/notifications/presentation/notifications_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../settings/fakes.dart' show FakeConnectivityService;
import 'support/fake_notifications_repository.dart';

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
      id: 'n-reminder',
      title: 'Recordatorio de entrenamiento',
      message: 'Registra tu sesión de hoy.',
      type: AppNotificationType.reminder,
      createdAt: now.subtract(const Duration(minutes: 30)),
      isRead: true,
    ),
  ];
}

Future<NotificationsViewModel> _pump(WidgetTester tester) async {
  final viewModel = NotificationsViewModel(initialNotifications: _seed());
  addTearDown(viewModel.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: NotificationsPage(
        viewModel: viewModel,
        connectivityService: FakeConnectivityService(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return viewModel;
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

/// Opacidad acumulada de los `Opacity`/`AnimatedOpacity` sobre [element].
double _inheritedOpacity(Element element) {
  var opacity = 1.0;
  element.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    if (widget is Opacity) opacity *= widget.opacity;
    if (widget is AnimatedOpacity) opacity *= widget.opacity;
    return true;
  });
  return opacity;
}

void main() {
  testWidgets('usa PageHeader con «Volver» anunciado una sola vez', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final router = GoRouter(
      initialLocation: '/app',
      routes: [
        GoRoute(
          path: '/app',
          builder: (context, state) => const Text('Inicio'),
          routes: [
            GoRoute(
              path: 'notificaciones',
              builder: (context, state) => NotificationsPage(
                viewModel: NotificationsViewModel(
                  initialNotifications: _seed(),
                ),
                connectivityService: FakeConnectivityService(),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/app/notificaciones');
    await tester.pumpAndSettle();

    expect(find.byType(PageHeader), findsOneWidget);
    expect(find.widgetWithText(PageHeader, 'Notificaciones'), findsOneWidget);
    expect(find.bySemanticsLabel('Volver'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsNothing);

    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Inicio'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('chips, acciones y «Marcar como leída» miden al menos 48 dp', (
    tester,
  ) async {
    await _pump(tester);

    for (final label in ['Todas', 'No leídas', 'Leídas']) {
      final chip = find.ancestor(
        of: find.text(label),
        matching: find.byType(InkWell),
      );
      expect(
        tester.getSize(chip.first).height,
        greaterThanOrEqualTo(48),
        reason: label,
      );
    }

    // Las acciones globales son SecondaryButton del DS (48 dp de área).
    for (final label in ['Marcar todas como leídas', 'Eliminar todas']) {
      final button = find.widgetWithText(SecondaryButton, label);
      expect(button, findsOneWidget, reason: label);
      final size = tester.getSize(button);
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
    }

    for (final tooltip in ['Marcar como leída', 'Marcar como no leída']) {
      final size = tester.getSize(find.byTooltip(tooltip).first);
      expect(size.width, greaterThanOrEqualTo(48), reason: tooltip);
      expect(size.height, greaterThanOrEqualTo(48), reason: tooltip);
    }
  });

  testWidgets('los chips de filtro se anuncian como botones con selección', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);

    final todas = tester.getSemantics(find.text('Todas'));
    expect(
      todas,
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    final leidas = tester.getSemantics(find.text('Leídas'));
    expect(
      leidas,
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    semantics.dispose();
  });

  testWidgets('el aviso leído no atenúa con opacidad y su texto cumple '
      '4.5:1 sobre el vidrio más claro', (tester) async {
    await _pump(tester);

    // Peor caso de fondo de tarjeta: degradado de GlassSurface en su punto
    // más claro sobre bg.mid.
    final background = Color.alphaBlend(
      AppColors.glassSurfaceTop,
      AppColors.bgMid,
    );

    final card = find.ancestor(
      of: find.text('Recordatorio de entrenamiento'),
      matching: find.byType(InkWell),
    );
    final texts = find.descendant(of: card.first, matching: find.byType(Text));
    expect(texts, findsWidgets);

    for (final element in texts.evaluate()) {
      final paragraph = element.renderObject! as RenderParagraph;
      final color = paragraph.text.style?.color;
      final text = (element.widget as Text).data ?? '';
      expect(color, isNotNull, reason: text);
      expect(_inheritedOpacity(element), 1.0, reason: text);
      final effective = Color.alphaBlend(color!, background);
      expect(
        _contrast(effective, background),
        greaterThanOrEqualTo(4.5),
        reason: '«$text» con ${color.toARGB32().toRadixString(16)}',
      );
    }
  });

  testWidgets('«Deshacer» usa el aviso del DS y expira solo', (tester) async {
    await _pump(tester);

    await tester.drag(
      find.byKey(const ValueKey('n-login')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app-snack-bar-neutral')), findsOneWidget);
    expect(find.text(notificationDeletedMessage), findsOneWidget);
    expect(find.widgetWithText(SnackBarAction, 'Deshacer'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(notificationDeletedMessage), findsNothing);
  });

  testWidgets('el error de carga usa el copy del glosario', (tester) async {
    final viewModel = NotificationsViewModel(
      repository: FakeRefreshNotificationsRepository(seed: _seed())
        ..fetchError = Exception('sin red'),
    );
    addTearDown(viewModel.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsPage(
          viewModel: viewModel,
          connectivityService: FakeConnectivityService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('No se pudieron cargar tus notificaciones'),
      findsOneWidget,
    );
    expect(find.text(apiNetworkErrorMessage), findsOneWidget);
  });

  test('la antigüedad sigue el glosario (día relativo, sin «d»)', () {
    final now = DateTime(2026, 12, 2, 18, 0);
    expect(notificationRelativeTime(now, now: now), 'Ahora');
    expect(
      notificationRelativeTime(DateTime(2026, 12, 2, 17, 50), now: now),
      'Hace 10 min',
    );
    expect(
      notificationRelativeTime(DateTime(2026, 12, 2, 9, 0), now: now),
      'Hace 9 h',
    );
    expect(
      notificationRelativeTime(DateTime(2026, 12, 1, 23, 0), now: now),
      'Ayer',
    );
    expect(
      notificationRelativeTime(DateTime(2026, 11, 29, 8, 0), now: now),
      'Hace 3 días',
    );
    expect(
      notificationRelativeTime(DateTime(2026, 11, 1, 8, 0), now: now),
      '1 nov 2026',
    );
  });
}
