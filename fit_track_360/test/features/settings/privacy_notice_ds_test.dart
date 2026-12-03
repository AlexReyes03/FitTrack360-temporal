import 'dart:async';
import 'dart:ui' show CheckedState;

import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/glass_surface.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/design_system/components/status_banner.dart';
import 'package:fit_track_360/design_system/tokens/app_colors.dart';
import 'package:fit_track_360/design_system/tokens/app_spacing.dart';
import 'package:fit_track_360/features/settings/domain/privacy_notice.dart';
import 'package:fit_track_360/features/settings/presentation/privacy_notice_page.dart';
import 'package:fit_track_360/features/settings/presentation/privacy_notice_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'fakes.dart';

/// UX fase B (P7): aviso de privacidad con PageHeader, estados remotos,
/// banner sin conexión, tokens y accesibilidad del design system.
Future<GoRouter> _pump(
  WidgetTester tester,
  FakePrivacyRepository repository, {
  String? userId = 'u1',
  bool online = true,
  bool pushed = false,
}) async {
  tester.view.physicalSize = const Size(1200, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final connectivity = FakeConnectivityService(online: online);
  Widget page() => PrivacyNoticePage(
    userId: userId,
    repository: repository,
    connectivityService: connectivity,
  );
  final router = GoRouter(
    initialLocation: pushed ? '/registro' : '/aviso-privacidad',
    routes: [
      GoRoute(
        path: '/registro',
        builder: (context, state) => Scaffold(
          body: Center(
            child: GestureDetector(
              onTap: () => context.push('/aviso-privacidad'),
              child: const Text('abrir aviso'),
            ),
          ),
        ),
      ),
      GoRoute(path: '/aviso-privacidad', builder: (_, _) => page()),
      GoRoute(path: '/app', builder: (_, _) => const Text('inicio')),
      GoRoute(path: '/login', builder: (_, _) => const Text('login')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  if (pushed) {
    await tester.pumpAndSettle();
    await tester.tap(find.text('abrir aviso'));
  }
  return router;
}

void main() {
  group('estados remotos (UX-03)', () {
    testWidgets('la carga usa RemoteLoadingView y no un spinner suelto', (
      tester,
    ) async {
      final gate = Completer<void>();
      final repo = FakePrivacyRepository()..noticeGate = gate.future;
      await _pump(tester, repo);
      await tester.pump();

      expect(find.byType(RemoteLoadingView), findsOneWidget);
      expect(find.text('Cargando el aviso de privacidad…'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RemoteLoadingView), findsNothing);
    });

    testWidgets('el error usa RemoteErrorView con «Reintentar»', (
      tester,
    ) async {
      final repo = FakePrivacyRepository()..noticeError = Exception('500');
      await _pump(tester, repo);
      await tester.pumpAndSettle();

      expect(find.byType(RemoteErrorView), findsOneWidget);
      expect(find.text(privacyUnavailableMessage), findsOneWidget);

      repo.noticeError = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Versión 2'), findsOneWidget);
    });

    testWidgets('la sesión expirada al cargar ofrece «Iniciar sesión»', (
      tester,
    ) async {
      final repo = FakePrivacyRepository()
        ..noticeError = const SessionExpiredException();
      await _pump(tester, repo);
      await tester.pumpAndSettle();

      expect(find.byType(RemoteErrorView), findsOneWidget);
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('login'), findsOneWidget);
    });

    testWidgets('sin secciones usa RemoteEmptyView', (tester) async {
      final repo = FakePrivacyRepository(
        notice: PrivacyNotice(
          version: '2',
          date: DateTime(2026, 11, 16),
          sections: const [],
        ),
      );
      await _pump(tester, repo);
      await tester.pumpAndSettle();

      expect(find.byType(RemoteEmptyView), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('sin red muestra el banner común sin conexión', (tester) async {
      await _pump(tester, FakePrivacyRepository(), online: false);
      await tester.pumpAndSettle();

      expect(find.text('Sin conexión'), findsOneWidget);
    });
  });

  group('componentes del DS (#222, #284)', () {
    testWidgets('usa PageHeader y «Volver» regresa a la pantalla anterior', (
      tester,
    ) async {
      await _pump(tester, FakePrivacyRepository(), pushed: true);
      await tester.pumpAndSettle();

      final header = tester.widget<PageHeader>(find.byType(PageHeader));
      expect(header.title, 'Aviso de privacidad');
      expect(find.byType(IconButton), findsNothing);

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('abrir aviso'), findsOneWidget);
    });

    testWidgets('abierto por enlace directo, «Volver» no queda sin efecto', (
      tester,
    ) async {
      await _pump(tester, FakePrivacyRepository());
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('inicio'), findsOneWidget);
    });

    testWidgets('sesión expirada al aceptar: aviso del DS y SecondaryButton', (
      tester,
    ) async {
      final repo = FakePrivacyRepository()
        ..consentError = const SessionExpiredException();
      await _pump(tester, repo);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('privacy-consent-checkbox')));
      await tester.pump();
      await tester.tap(find.text('Aceptar aviso'));
      await tester.pumpAndSettle();

      expect(find.byType(TextButton), findsNothing);
      expect(
        find.ancestor(
          of: find.text(privacySessionExpiredMessage),
          matching: find.byType(StatusBanner),
        ),
        findsOneWidget,
      );
      final login = find.byKey(const Key('privacy-login'));
      expect(tester.widget(login), isA<SecondaryButton>());
      expect(tester.getSize(login).height, greaterThanOrEqualTo(48));
    });

    testWidgets('«Registrando…» usa el carácter de puntos suspensivos', (
      tester,
    ) async {
      final gate = Completer<void>();
      final repo = FakePrivacyRepository()..consentGate = gate.future;
      await _pump(tester, repo);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('privacy-consent-checkbox')));
      await tester.pump();
      await tester.tap(find.text('Aceptar aviso'));
      await tester.pump();

      expect(find.text('Registrando…'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
    });
  });

  group('tokens y accesibilidad (#221, #226)', () {
    testWidgets('las tarjetas usan cardPadding y la columna contentMaxWidth', (
      tester,
    ) async {
      await _pump(tester, FakePrivacyRepository());
      await tester.pumpAndSettle();

      final cards = tester.widgetList<GlassSurface>(find.byType(GlassSurface));
      expect(cards, hasLength(2));
      for (final card in cards) {
        expect(card.padding, const EdgeInsets.all(AppSpacing.cardPadding));
      }
      expect(
        tester.getSize(find.byType(ListView)).width,
        lessThanOrEqualTo(AppSpacing.contentMaxWidth),
      );
    });

    testWidgets('la versión usa textSecondary para el contraste 4.5:1', (
      tester,
    ) async {
      await _pump(tester, FakePrivacyRepository());
      await tester.pumpAndSettle();

      final version = tester.widget<Text>(
        find.byKey(const Key('privacy-version')),
      );
      expect(version.style?.color, AppColors.textSecondary);
    });

    testWidgets('títulos de sección se anuncian como encabezados', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, FakePrivacyRepository());
      await tester.pumpAndSettle();

      for (final text in ['Aviso de privacidad', 'Cuenta', 'Consentimiento']) {
        final data = tester.getSemantics(find.text(text)).getSemanticsData();
        expect(data.flagsCollection.isHeader, isTrue, reason: text);
      }
      handle.dispose();
    });

    testWidgets('la casilla mide 48 dp y anuncia si está marcada', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, FakePrivacyRepository());
      await tester.pumpAndSettle();

      final checkbox = find.byKey(const Key('privacy-consent-checkbox'));
      expect(tester.getSize(checkbox).height, greaterThanOrEqualTo(48));
      var data = tester.getSemantics(checkbox).getSemanticsData();
      expect(data.flagsCollection.isChecked, CheckedState.isFalse);

      await tester.tap(checkbox);
      await tester.pump();
      data = tester.getSemantics(checkbox).getSemanticsData();
      expect(data.flagsCollection.isChecked, CheckedState.isTrue);
      handle.dispose();
    });
  });
}
