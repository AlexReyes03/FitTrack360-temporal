import 'dart:ui' show Tristate;

import 'package:fit_track_360/app/app.dart';
import 'package:fit_track_360/design_system/components/glass_bottom_sheet.dart';
import 'package:fit_track_360/design_system/components/glass_dialog.dart';
import 'package:fit_track_360/features/auth/presentation/widgets/google_sign_in_section.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_range_selector.dart';
import 'package:fit_track_360/features/workouts/data/workout_session.dart';
import 'package:fit_track_360/features/workouts/domain/workout_set.dart';
import 'package:fit_track_360/features/workouts/presentation/workouts_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-14 (#338, H-19 de QA7): accesibilidad observada con `ax` en iOS.
Widget _app(Widget child) => MaterialApp(
  locale: fitTrackLocale,
  supportedLocales: fitTrackSupportedLocales,
  localizationsDelegates: fitTrackLocalizationsDelegates,
  home: Scaffold(body: Center(child: child)),
);

SemanticsData _data(WidgetTester tester, Finder finder) =>
    tester.getSemantics(finder).getSemanticsData();

/// Etiquetas de todos los nodos de semántica con texto.
List<String> _labels(WidgetTester tester) => find.semantics
    .byPredicate((node) => node.label.isNotEmpty)
    .evaluate()
    .map((node) => node.label)
    .toList();

void main() {
  testWidgets('H-19a: la tarjeta del historial es un solo botón con resumen', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final startedAt = DateTime(2026, 12, 1, 7, 5);
    var taps = 0;
    await tester.pumpWidget(
      _app(
        WorkoutHistoryCard(
          now: DateTime(2026, 12, 1, 10),
          onTap: () => taps++,
          session: WorkoutSession(
            id: 's1',
            userId: 'u1',
            startedAt: startedAt,
            endedAt: startedAt.add(const Duration(minutes: 45)),
            notes: 'Pierna pesada',
            createdAt: startedAt,
            updatedAt: startedAt,
            sets: const [
              WorkoutSet(exerciseName: 'Sentadilla', weightKg: 60, reps: 8),
              WorkoutSet(exerciseName: 'Sentadilla', weightKg: 60, reps: 8),
            ],
          ),
        ),
      ),
    );

    const label =
        'Sesión, Hoy, 7:05, duración 45 min, 1 ejercicio, 2 series, '
        'Pierna pesada';
    final card = _data(tester, find.bySemanticsLabel(label));
    expect(card.flagsCollection.isButton, isTrue);
    expect(card.hasAction(SemanticsAction.tap), isTrue);
    // Los textos visibles ya no salen como nodos sueltos (StaticText).
    expect(_labels(tester), isNot(contains('Hoy · 7:05')));
    expect(_labels(tester), isNot(contains('Pierna pesada')));

    tester.semantics.tap(find.semantics.byLabel(label));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('H-19b: el selector de rango expone cuál está seleccionado', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        ProgressRangeSelector(selected: ProgressRange.d30, onSelected: (_) {}),
      ),
    );

    for (final range in ProgressRange.values) {
      final data = _data(tester, find.bySemanticsLabel(range.description));
      expect(data.flagsCollection.isButton, isTrue, reason: range.name);
      expect(
        data.flagsCollection.isInMutuallyExclusiveGroup,
        isTrue,
        reason: range.name,
      );
      expect(
        data.flagsCollection.isSelected,
        range == ProgressRange.d30 ? Tristate.isTrue : Tristate.isFalse,
        reason: range.name,
      );
    }
    handle.dispose();
  });

  testWidgets('H-19c: «Continuar con Google» se anuncia una sola vez', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      _app(GoogleSignInButton(onGooglePressed: () => taps++)),
    );

    final data = _data(tester, find.bySemanticsLabel('Continuar con Google'));
    expect(data.label, 'Continuar con Google');
    expect(data.flagsCollection.isButton, isTrue);
    expect(_labels(tester), ['Continuar con Google']);

    tester.semantics.tap(find.semantics.byLabel('Continuar con Google'));
    expect(taps, 1);
    handle.dispose();
  });

  group('H-19d: los fondos modales se anuncian «Cerrar»', () {
    Future<void> open(
      WidgetTester tester,
      void Function(BuildContext) show,
    ) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => show(context),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    void expectNoDefaultLabels(WidgetTester tester) {
      final labels = _labels(tester);
      expect(labels, contains('Cerrar'));
      expect(labels, isNot(contains('Descartar')));
      expect(labels, isNot(contains('Lámina')));
    }

    testWidgets('hoja glass', (tester) async {
      final handle = tester.ensureSemantics();
      await open(
        tester,
        (context) => showGlassBottomSheet<void>(
          context: context,
          builder: (_) => const Text('Contenido'),
        ),
      );
      expectNoDefaultLabels(tester);
      handle.dispose();
    });

    testWidgets('diálogo de confirmación glass', (tester) async {
      final handle = tester.ensureSemantics();
      await open(
        tester,
        (context) => showGlassConfirmDialog(
          context: context,
          title: '¿Eliminar esta comida?',
          confirmLabel: 'Eliminar',
          destructive: true,
        ),
      );
      expectNoDefaultLabels(tester);
      handle.dispose();
    });

    testWidgets('diálogo por defecto de Material', (tester) async {
      final handle = tester.ensureSemantics();
      await open(
        tester,
        (context) => showDialog<void>(
          context: context,
          builder: (_) => const AlertDialog(content: Text('Hola')),
        ),
      );
      expectNoDefaultLabels(tester);
      handle.dispose();
    });
  });
}
