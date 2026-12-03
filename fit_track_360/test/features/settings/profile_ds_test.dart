import 'dart:async';
import 'dart:io';

import 'package:fit_track_360/features/auth/data/auth_api.dart'
    show apiNetworkErrorMessage;
import 'package:fit_track_360/core/notifications/reminder_service.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/glass_dialog.dart';
import 'package:fit_track_360/design_system/components/glass_surface.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/design_system/components/status_banner.dart';
import 'package:fit_track_360/design_system/tokens/app_spacing.dart';
import 'package:fit_track_360/design_system/widgets/ds_text_field.dart';
import 'package:fit_track_360/features/settings/domain/user_profile.dart';
import 'package:fit_track_360/features/settings/presentation/profile_page.dart';
import 'package:fit_track_360/features/settings/presentation/widgets/profile_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'fakes.dart';

/// UX fase B (P7): Perfil con los tokens, componentes, estados y la
/// accesibilidad del design system (#221, #222, #223, #225, #226, #284).
Future<FakeProfileRepository> _pump(
  WidgetTester tester, {
  FakeProfileRepository? repository,
  FakeReminderService? reminders,
  bool online = true,
}) async {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = repository ?? FakeProfileRepository();
  final push = FakePushDeviceLifecycle();
  final router = GoRouter(
    initialLocation: '/app/perfil',
    routes: [
      GoRoute(
        path: '/app/perfil',
        builder: (context, state) => ProfilePage(
          repository: repo,
          reminderService: reminders ?? FakeReminderService(),
          biometricService: FakeBiometricService(),
          exportSharer: FakeExportSharer(),
          privacyRepository: FakePrivacyRepository(),
          connectivityService: FakeConnectivityService(online: online),
          pushDeviceService: push,
        ),
      ),
      GoRoute(path: '/login', builder: (context, state) => const Text('login')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  return repo;
}

Finder _field(String label) => find.descendant(
  of: find.widgetWithText(DsTextField, label),
  matching: find.byType(EditableText),
);

TextField _textField(WidgetTester tester, String label) =>
    tester.widget<TextField>(
      find.descendant(
        of: find.widgetWithText(DsTextField, label),
        matching: find.byType(TextField),
      ),
    );

bool _hasFocus(WidgetTester tester, String label) =>
    tester.widget<EditableText>(_field(label)).focusNode.hasFocus;

void main() {
  group('tokens y layout', () {
    testWidgets('las tarjetas usan AppSpacing.cardPadding', (tester) async {
      await _pump(tester);

      final cards = tester.widgetList<GlassSurface>(find.byType(GlassSurface));
      expect(cards, isNotEmpty);
      for (final card in cards) {
        expect(
          card.padding,
          const EdgeInsets.all(AppSpacing.cardPadding),
          reason: 'Perfil usa el padding común de las tarjetas de contenido.',
        );
      }
    });

    testWidgets('la columna se limita con AppSpacing.contentMaxWidth', (
      tester,
    ) async {
      await _pump(tester);

      final box = tester.getSize(find.byType(ListView).first);
      expect(box.width, lessThanOrEqualTo(AppSpacing.contentMaxWidth));
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is ConstrainedBox &&
              w.constraints.maxWidth == AppSpacing.contentMaxWidth,
        ),
        findsWidgets,
      );
    });
  });

  group('componentes del DS', () {
    testWidgets('usa PageHeader con título de encabezado y «Volver»', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);

      final header = tester.widget<PageHeader>(find.byType(PageHeader));
      expect(header.title, 'Perfil');
      expect(header.showBack, isTrue);
      expect(find.byType(GlassBackButton), findsOneWidget);
      expect(find.byType(IconButton), findsNothing);
      final title = tester.getSemantics(find.text('Perfil'));
      expect(title.flagsCollection.isHeader, isTrue);
      handle.dispose();
    });

    testWidgets('«Abrir ajustes» es un SecondaryButton de 48 dp', (
      tester,
    ) async {
      await _pump(
        tester,
        reminders: FakeReminderService(
          permission: ReminderPermission.permanentlyDenied,
        ),
      );
      await tester.tap(find.byKey(const Key('reminder-switch')));
      await tester.pumpAndSettle();

      final button = find.widgetWithText(SecondaryButton, 'Abrir ajustes');
      expect(button, findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    });

    testWidgets('los avisos de Perfil son StatusBanner del DS', (tester) async {
      await _pump(tester);
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('profile-form-feedback')),
          matching: find.byType(StatusBanner),
        ),
        findsOneWidget,
      );
    });

    testWidgets('descartar cambios sigue en GlassDialog', (tester) async {
      await _pump(tester);
      await tester.enterText(_field('Nombre'), 'Bea');
      await tester.pump();
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();

      expect(
        find.ancestor(
          of: find.text('¿Descartar cambios?'),
          matching: find.byType(GlassDialog),
        ),
        findsOneWidget,
      );
    });

    testWidgets('eliminar cuenta en curso usa el indicador del DS', (
      tester,
    ) async {
      final repo = FakeProfileRepository();
      final gate = Completer<void>();
      repo.deleteGate = gate.future;
      await _pump(tester, repository: repo);
      await tester.tap(find.text('Eliminar mi cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pump();

      expect(find.text('Eliminando cuenta…'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('delete-account-row')),
          matching: find.byType(RemoteLoadingIndicator),
        ),
        findsOneWidget,
      );

      gate.complete();
      await tester.pumpAndSettle();
    });
  });

  group('estados remotos', () {
    testWidgets('la carga usa RemoteLoadingView', (tester) async {
      final repo = _SlowRepository();
      tester.view.physicalSize = const Size(1200, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ProfilePage(
            repository: repo,
            reminderService: FakeReminderService(),
            biometricService: FakeBiometricService(),
            exportSharer: FakeExportSharer(),
            connectivityService: FakeConnectivityService(),
            pushDeviceService: FakePushDeviceLifecycle(),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(RemoteLoadingView), findsOneWidget);
      repo.gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('el error usa el copy del glosario y deja cerrar sesión', (
      tester,
    ) async {
      final repo = FakeProfileRepository()..fetchError = Exception('500');
      await _pump(tester, repository: repo, online: false);

      expect(find.byType(RemoteErrorView), findsOneWidget);
      expect(find.text('No se pudo cargar tu perfil'), findsOneWidget);
      expect(find.text(apiNetworkErrorMessage), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
      expect(
        find.byKey(const Key('profile-error-logout-button')),
        findsOneWidget,
      );
    });
  });

  group('accesibilidad', () {
    testWidgets('opciones, filas e interruptores miden al menos 48 dp', (
      tester,
    ) async {
      await _pump(tester);

      for (final label in ['Kilogramos', 'Libras', 'Kilómetros', 'Millas']) {
        final option = find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Semantics && w.properties.inMutuallyExclusiveGroup == true,
          ),
        );
        expect(
          tester.getSize(option.first).height,
          greaterThanOrEqualTo(48),
          reason: label,
        );
      }
      for (final row in find.byType(ProfileActionRow).evaluate()) {
        expect(
          tester.getSize(find.byWidget(row.widget)).height,
          greaterThanOrEqualTo(48),
        );
      }
      expect(
        tester.getSize(find.byKey(const Key('reminder-switch'))).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('las filas de acción se anuncian como botones', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);

      for (final label in [
        'Exportar mis datos',
        'Aviso de privacidad',
        'Eliminar mi cuenta',
      ]) {
        final data = tester.getSemantics(find.text(label)).getSemanticsData();
        expect(data.flagsCollection.isButton, isTrue, reason: label);
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: label);
        expect(data.label, contains(label));
      }
      handle.dispose();
    });

    testWidgets('el texto secundario cumple 4.5:1 (sin textMuted)', (
      tester,
    ) async {
      await _pump(tester, repository: FakeProfileRepository()..workouts = null);
      final text = tester.widget<Text>(
        find.text('El resumen histórico no está disponible por ahora.'),
      );
      expect(text.style?.color, isNot(const Color(0xFF8A8A93)));
    });
  });

  group('teclado', () {
    testWidgets('el formulario está en un AutofillGroup y el nombre se '
        'autocompleta', (tester) async {
      await _pump(tester);

      expect(
        find.ancestor(
          of: _field('Nombre'),
          matching: find.byType(AutofillGroup),
        ),
        findsOneWidget,
      );
      final name = _textField(tester, 'Nombre');
      expect(name.autofillHints, contains(AutofillHints.name));
      expect(name.textCapitalization, TextCapitalization.words);
      expect(name.textInputAction, TextInputAction.next);
    });

    testWidgets('«Siguiente» avanza campo por campo y el último es «Listo»', (
      tester,
    ) async {
      await _pump(tester);
      const order = [
        'Nombre',
        'Calorías (kcal)',
        'Proteína (g)',
        'Carbohidratos (g)',
        'Grasa (g)',
        'Descanso entre series (s)',
      ];
      for (final label in order.take(order.length - 1)) {
        expect(
          _textField(tester, label).textInputAction,
          TextInputAction.next,
          reason: label,
        );
      }
      expect(
        _textField(tester, order.last).textInputAction,
        TextInputAction.done,
      );

      await tester.tap(_field(order.first));
      await tester.pump();
      for (var i = 1; i < order.length; i++) {
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pump();
        expect(_hasFocus(tester, order[i]), isTrue, reason: order[i]);
      }
    });

    testWidgets('«Listo» en el último campo guarda los cambios', (
      tester,
    ) async {
      final repo = await _pump(tester);
      await tester.enterText(_field('Descanso entre series (s)'), '120');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(repo.updates, hasLength(1));
      expect(repo.updates.single.preferences!.restSeconds, 120);
      expect(find.text('Cambios guardados.'), findsOneWidget);
    });
  });

  test('sin botones privados en los controles de Perfil', () {
    // `ProfileGlassButton` se reemplazó por `SecondaryButton` (#222).
    final source = File(
      'lib/features/settings/presentation/widgets/profile_controls.dart',
    ).readAsStringSync();
    expect(source, isNot(contains('class ProfileGlassButton')));
    expect(source, isNot(contains('CircularProgressIndicator(')));
  });
}

/// Retrasa el GET para observar el estado de carga.
class _SlowRepository extends FakeProfileRepository {
  final gate = Completer<void>();

  @override
  Future<UserProfile?> fetchProfile() async {
    await gate.future;
    return super.fetchProfile();
  }
}
