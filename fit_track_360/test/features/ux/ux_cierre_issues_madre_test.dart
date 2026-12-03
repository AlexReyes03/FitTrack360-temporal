import 'package:fit_track_360/core/widgets/offline_banner.dart';
import 'package:fit_track_360/design_system/components/primary_button.dart';
import 'package:fit_track_360/features/meals/domain/macros.dart';
import 'package:fit_track_360/features/meals/domain/meal_item.dart';
import 'package:fit_track_360/features/meals/presentation/meal_item_form_page.dart';
import 'package:fit_track_360/features/meals/presentation/meals_view_model.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_checkin_card.dart';
import 'package:fit_track_360/features/workouts/data/workout_page.dart';
import 'package:fit_track_360/features/workouts/data/workout_session.dart';
import 'package:fit_track_360/features/workouts/data/workouts_api.dart';
import 'package:fit_track_360/features/workouts/domain/workout_session_draft.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../settings/fakes.dart' show FakeConnectivityService;

/// Cierre de las issues madre de UX (#221, #222, #223, #225, #226, #284):
/// huecos que quedaban tras la fase B.
void main() {
  group('Banner sin conexión en los formularios (UX-03, #223)', () {
    testWidgets('Editar alimento muestra el banner común', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MealItemFormPage(
            item: const MealItem(
              id: 'i1',
              name: 'Arroz',
              servingG: 150,
              macros: Macros(kcal: 195, proteinG: 4, carbsG: 42, fatG: 0.5),
            ),
            onSave: (_) async => MealMutationResult.success,
            connectivityService: FakeConnectivityService(online: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineBanner), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
    });

    testWidgets('Registrar entrenamiento pasado muestra el banner común', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutFormPage(
            api: _Api(),
            connectivityService: FakeConnectivityService(online: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineBanner), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
    });

    testWidgets('con red no aparece', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutFormPage(
            api: _Api(),
            connectivityService: FakeConnectivityService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sin conexión'), findsNothing);
    });
  });

  group('Teclado en la medición de Progreso (UX-06, #226)', () {
    Future<List<ProgressCheckInDraft>> pumpCard(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final submitted = <ProgressCheckInDraft>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProgressCheckInCard(onSubmit: submitted.add),
            ),
          ),
        ),
      );
      return submitted;
    }

    TextField field(WidgetTester tester, String key) => tester.widget(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(TextField),
      ),
    );

    testWidgets('«Siguiente» en las medidas y «Listo» en las notas', (
      tester,
    ) async {
      await pumpCard(tester);
      for (final key in const [
        'checkin-weight-field',
        'checkin-body-fat-field',
        'checkin-waist-field',
      ]) {
        expect(field(tester, key).textInputAction, TextInputAction.next);
      }
      expect(
        field(tester, 'checkin-notes-field').textInputAction,
        TextInputAction.done,
      );
    });

    testWidgets('«Listo» en las notas guarda la medición', (tester) async {
      final submitted = await pumpCard(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('checkin-weight-field')),
          matching: find.byType(EditableText),
        ),
        '70',
      );
      await tester.tap(find.byKey(const Key('checkin-notes-field')));
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(submitted.single.weightKg, 70);
    });

    testWidgets('guardando: PrimaryButton con estado de carga', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProgressCheckInCard(isSubmitting: true),
            ),
          ),
        ),
      );
      final button = tester.widget<PrimaryButton>(find.byType(PrimaryButton));
      expect(button.isLoading, isTrue);
      expect(button.label, 'Guardar medición');
      expect(button.loadingLabel, 'Guardando…');
    });
  });
}

class _Api implements WorkoutsApi {
  @override
  Future<WorkoutSession> create(WorkoutSessionDraft draft) =>
      throw UnimplementedError();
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
