import 'dart:convert';

import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/features/workouts/data/workout_page.dart';
import 'package:fit_track_360/features/workouts/data/workout_session.dart';
import 'package:fit_track_360/features/workouts/data/workouts_api.dart';
import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/presentation/tracker_page.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/workout_number_field.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_form_page.dart';
import 'package:fit_track_360/features/workouts/presentation/workouts_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../settings/fakes.dart' show FakeConnectivityService;
import 'fake_workouts_repository.dart';

/// Ancho lógico de un iPhone 17 Pro (393 × 852 pt).
const _iphone = Size(393, 852);

void _useIphone(WidgetTester tester) {
  tester.view
    ..physicalSize = _iphone * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget _scaled(Widget child, double scale) => MediaQuery(
  data: MediaQueryData(size: _iphone, textScaler: TextScaler.linear(scale)),
  child: child,
);

WorkoutsApi _emptyApi() => WorkoutsApi(
  ApiClient(
    storage: FakeSessionStorage(),
    httpClient: MockClient(
      (_) async => http.Response.bytes(utf8.encode('[]'), 200),
    ),
  ),
);

class _FormApi implements WorkoutsApi {
  @override
  Future<WorkoutSession> create(WorkoutSessionDraft draft) async =>
      fakeSession();
  @override
  Future<WorkoutSession> update(String id, Map<String, dynamic> payload) =>
      throw UnimplementedError();
  @override
  Future<WorkoutSession> createWithPayload(Map<String, dynamic> payload) =>
      throw UnimplementedError();
  @override
  Future<void> delete(String id) => throw UnimplementedError();
  @override
  Future<WorkoutSession> getById(String id) => throw UnimplementedError();
  @override
  Future<List<WorkoutSession>> list() async => const [];

  @override
  Future<WorkoutPage> fetchPage({
    int page = 1,
    int pageSize = WorkoutsApi.defaultPageSize,
    DateTime? to,
    String? toId,
  }) async =>
      WorkoutPage(items: const [], total: 0, page: page, pageSize: pageSize);
}

/// Un texto cabe en una sola línea y no se corta con «…».
void _expectSingleLine(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  final lineHeight =
      paragraph.text.style!.fontSize! *
      paragraph.textScaler.scale(1) *
      (paragraph.text.style!.height ?? 1.5);
  expect(
    paragraph.size.height,
    lessThan(lineHeight * 1.6),
    reason: '«$text» no debe partirse en dos líneas',
  );
  expect(
    paragraph.didExceedMaxLines,
    isFalse,
    reason: '«$text» no debe truncarse',
  );
}

void main() {
  group('Entrenos en un iPhone (393 pt)', () {
    for (final scale in [1.0, 1.3]) {
      testWidgets('el título «Entrenamientos» no se parte (texto x$scale)', (
        tester,
      ) async {
        _useIphone(tester);
        await tester.pumpWidget(
          _scaled(
            MaterialApp(
              home: WorkoutsPage(
                api: _emptyApi(),
                connectivityService: FakeConnectivityService(),
              ),
            ),
            scale,
          ),
        );
        await tester.pumpAndSettle();

        _expectSingleLine(tester, 'Entrenamientos');
        expect(find.text('Ver rutinas'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final scale in [1.0, 1.3]) {
      testWidgets(
        'QA-12 H-01: «Registrar entrenamiento pasado» va completo en una '
        'línea (texto x$scale)',
        (tester) async {
          _useIphone(tester);
          await tester.pumpWidget(
            _scaled(
              MaterialApp(
                home: WorkoutFormPage(
                  api: _FormApi(),
                  connectivityService: FakeConnectivityService(),
                ),
              ),
              scale,
            ),
          );
          await tester.pumpAndSettle();

          const title = 'Registrar entrenamiento pasado';
          _expectSingleLine(tester, title);
          final text = tester.widget<Text>(find.text(title));
          expect(text.maxLines, 1);
          expect(text.overflow, isNot(TextOverflow.ellipsis));
          expect(
            find.ancestor(
              of: find.text(title),
              matching: find.byWidgetPredicate(
                (w) => w is FittedBox && w.fit == BoxFit.scaleDown,
              ),
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('«Siguiente» cabe completo y se anuncia completo', (
      tester,
    ) async {
      _useIphone(tester);
      final handle = tester.ensureSemantics();
      var next = false;
      await tester.pumpWidget(
        MaterialApp(
          home: TrackerPage(
            onPreviousExercise: () {},
            onNextExercise: () => next = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      _expectSingleLine(tester, 'Siguiente');
      _expectSingleLine(tester, 'Anterior');
      expect(
        tester.getSemantics(find.text('Siguiente')),
        isSemantics(
          label: 'Siguiente ejercicio',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('Anterior')),
        isSemantics(
          label: 'Ejercicio anterior',
          isButton: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(find.text('Siguiente'));
      expect(next, isTrue);
      handle.dispose();
    });
  });

  group('accesibilidad de los controles de entrenamientos', () {
    testWidgets('los botones glass se exponen como botones', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SecondaryButton(label: 'Editar', onPressed: () {}),
                SecondaryButton(label: 'Compartir', onPressed: () {}),
                SecondaryButton(label: 'Ver rutinas', onPressed: () {}),
                SecondaryButton(label: 'Pausar', onPressed: () {}),
                const SecondaryButton(label: 'Deshabilitado'),
              ],
            ),
          ),
        ),
      );

      for (final label in ['Editar', 'Compartir', 'Ver rutinas', 'Pausar']) {
        expect(
          tester.getSemantics(find.text(label)),
          isSemantics(
            label: label,
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
          reason: '«$label» debe anunciarse como botón',
        );
      }
      expect(
        tester.getSemantics(find.text('Deshabilitado')),
        isSemantics(
          label: 'Deshabilitado',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      handle.dispose();
    });

    testWidgets('los controles del tracker miden al menos 48 pt', (
      tester,
    ) async {
      _useIphone(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: TrackerPage(onPreviousExercise: () {}, onNextExercise: () {}),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

      final scrollable = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            widget.axisDirection == AxisDirection.down &&
            widget.restorationId != 'editable',
      );
      await tester.scrollUntilVisible(
        find.text('Agregar serie'),
        250,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      final stepper = tester.getSize(find.byTooltip('Aumentar peso').first);
      expect(stepper.width, greaterThanOrEqualTo(48));
      expect(stepper.height, greaterThanOrEqualTo(48));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('el campo «Duración» tiene etiqueta accesible', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(home: WorkoutFormPage(api: _FormApi())),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.byKey(const Key('workout-duration'))),
        isSemantics(label: 'Duración (minutos)', isTextField: true),
      );
      expect(find.byType(WorkoutNumberField), findsWidgets);
      handle.dispose();
    });
  });
}
