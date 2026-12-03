import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
import 'package:fit_track_360/features/progress/domain/body_metric.dart';
import 'package:fit_track_360/features/progress/presentation/progress_view_model.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_checkin_card.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_history_card.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_weight_chart_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_progress_metrics_repository.dart';
import 'support/fake_progress_photos_repository.dart';

const _pounds = MeasurementUnits(weight: WeightUnit.lb);
final DateTime _now = DateTime.utc(2026, 11, 22, 12);

FakeProgressMetricsRepository _metrics() => FakeProgressMetricsRepository(
  series: ProgressSeries(
    from: null,
    to: null,
    count: 2,
    latest: null,
    points: [
      sampleSeriesPoint(
        id: 'a',
        measuredAt: DateTime.utc(2026, 11, 15, 12),
        weightKg: 71,
      ),
      sampleSeriesPoint(id: 'b', measuredAt: _now, weightKg: 70.5),
    ],
  ),
  history: [
    sampleBodyMetric(id: 'b', measuredAt: _now, weightKg: 70.5),
    sampleBodyMetric(
      id: 'a',
      measuredAt: DateTime.utc(2026, 11, 15, 12),
      weightKg: 71,
    ),
  ],
);

ProgressViewModel _vm(
  UnitsPreference units, [
  FakeProgressMetricsRepository? metrics,
]) => ProgressViewModel(
  unitsPreference: units,
  photos: FakeProgressPhotosRepository(),
  metrics: metrics ?? _metrics(),
  clock: () => _now,
);

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  group('ProgressViewModel', () {
    test('marca gráfica e historial con la unidad elegida', () async {
      final vm = _vm(UnitsPreference()..update(_pounds));
      await vm.reloadMetrics();

      expect(vm.units, _pounds);
      expect(vm.chartData.units, _pounds);
      expect(vm.chartData.currentWeightKg, 70.5); // los datos siguen en kg
      expect(vm.historyEntries.every((e) => e.units == _pounds), isTrue);
      vm.dispose();
    });

    test('sin métricas el formulario también usa la unidad elegida', () async {
      final vm = ProgressViewModel(
        unitsPreference: UnitsPreference()..update(_pounds),
        photos: FakeProgressPhotosRepository(),
      );
      await vm.reloadMetrics();

      expect(vm.chartData.units, _pounds);
      vm.dispose();
    });

    test('cambiar la preferencia actualiza sin volver a pedir datos', () async {
      final units = UnitsPreference();
      final metrics = _metrics();
      final vm = _vm(units, metrics);
      await vm.reloadMetrics();
      expect(vm.chartData.units, MeasurementUnits.metric);

      var notified = 0;
      vm.addListener(() => notified++);
      units.update(_pounds);

      expect(vm.chartData.units, _pounds);
      expect(vm.historyEntries.first.units, _pounds);
      expect(metrics.seriesRequests, hasLength(1));
      expect(notified, 1);

      vm.dispose();
      units.update(MeasurementUnits.metric); // ya sin listener: no falla
    });

    test('un check-in capturado en lb llega al API en kg', () async {
      final metrics = _metrics();
      final vm = _vm(UnitsPreference()..update(_pounds), metrics);
      await vm.reloadMetrics();

      await vm.submitCheckIn(
        ProgressCheckInDraft(
          weightKg: _pounds.parseWeightToKg('150')!,
          notesText: '',
          hasPhotoSelected: false,
        ),
      );

      expect(metrics.created.single.weightKg, closeTo(68.0388555, 1e-6));
      vm.dispose();
    });
  });

  group('widgets', () {
    testWidgets('el check-in captura en lb y entrega kg', (tester) async {
      ProgressCheckInDraft? submitted;
      await tester.pumpWidget(
        _wrap(
          ProgressCheckInCard(
            units: _pounds,
            onSubmit: (draft) => submitted = draft,
          ),
        ),
      );

      expect(find.text('Peso corporal (lb)'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('checkin-weight-field')),
        '150',
      );
      await tester.ensureVisible(find.text('Guardar medición'));
      await tester.tap(find.text('Guardar medición'));
      await tester.pump();

      expect(submitted?.weightKg, closeTo(68.0388555, 1e-6));
    });

    testWidgets('el check-in en lb avisa el rango en libras', (tester) async {
      await tester.pumpWidget(
        _wrap(ProgressCheckInCard(units: _pounds, onSubmit: (_) {})),
      );
      await tester.enterText(
        find.byKey(const Key('checkin-weight-field')),
        '30',
      );
      await tester.ensureVisible(find.text('Guardar medición'));
      await tester.tap(find.text('Guardar medición'));
      await tester.pump();

      expect(
        find.text('Ingresa un peso válido entre 44.1 y 1102.3 lb.'),
        findsOneWidget,
      );
    });
    const chart = ProgressChartData(
      currentWeightKg: 70.5,
      periodDeltaKg: -0.5,
      averageWeightKg: 70.75,
      points: [
        ProgressChartPoint(label: '15 nov', weightKg: 71),
        ProgressChartPoint(label: '22 nov', weightKg: 70.5),
      ],
      units: _pounds,
    );

    testWidgets('UX-14: la gráfica muestra valores y eje en lb', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const ProgressWeightChartCard(
            range: ProgressRange.d7,
            status: ProgressSectionStatus.data,
            data: chart,
          ),
        ),
      );

      expect(find.text('155.4 lb'), findsWidgets); // actual y mínimo del eje
      expect(find.text('\u22121.1 lb'), findsOneWidget);
      expect(find.text('156.0 lb'), findsWidgets); // promedio y mitad del eje
      expect(find.text('156.5 lb'), findsOneWidget); // máximo del eje
      expect(find.textContaining('kg'), findsNothing);
      final summary = tester
          .getSemantics(
            find.byKey(const Key('progress-weight-chart-semantics')),
          )
          .label;
      expect(summary, contains('Peso actual 155.4 lb'));
      expect(summary, contains('variación \u22121.1 lb'));
      expect(summary, isNot(contains('kg')));
    });

    Finder yAxisLabels() => find.descendant(
      of: find.byKey(const Key('progress-weight-chart-y-axis')),
      matching: find.byType(Text),
    );

    Future<void> pumpChart(WidgetTester tester, ProgressChartData data) =>
        tester.pumpWidget(
          _wrap(
            ProgressWeightChartCard(
              range: ProgressRange.d7,
              status: ProgressSectionStatus.data,
              data: data,
            ),
          ),
        );

    testWidgets(
      'Refs #294: con un solo registro el eje Y muestra una sola etiqueta',
      (tester) async {
        await pumpChart(
          tester,
          const ProgressChartData(
            currentWeightKg: 70.5,
            periodDeltaKg: 0,
            averageWeightKg: 70.5,
            points: [ProgressChartPoint(label: '22 nov', weightKg: 70.5)],
          ),
        );

        expect(yAxisLabels(), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('progress-weight-chart-y-axis')),
            matching: find.text('70.5 kg'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Refs #294: si el rango redondea a cero en la unidad, no repite etiquetas',
      (tester) async {
        await pumpChart(
          tester,
          const ProgressChartData(
            currentWeightKg: 70.51,
            periodDeltaKg: 0.02,
            averageWeightKg: 70.5,
            points: [
              ProgressChartPoint(label: '15 nov', weightKg: 70.49),
              ProgressChartPoint(label: '22 nov', weightKg: 70.51),
            ],
          ),
        );
        expect(yAxisLabels(), findsOneWidget);

        // Mínimo y máximo distintos pero la mitad coincide con uno: 2 etiquetas.
        await pumpChart(
          tester,
          const ProgressChartData(
            currentWeightKg: 70.6,
            periodDeltaKg: 0.1,
            averageWeightKg: 70.55,
            points: [
              ProgressChartPoint(label: '15 nov', weightKg: 70.5),
              ProgressChartPoint(label: '22 nov', weightKg: 70.6),
            ],
          ),
        );
        final texts = tester
            .widgetList<Text>(yAxisLabels())
            .map((t) => t.data)
            .toList();
        expect(texts, ['70.6 kg', '70.5 kg']);
      },
    );

    testWidgets('UX-14: el historial muestra peso y variación en lb', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const ProgressHistoryCard(
            status: ProgressSectionStatus.data,
            entries: [
              ProgressHistoryEntry(
                dateLabel: '22 nov',
                weightKg: 70.5,
                weeklyDiffKg: -0.5,
                units: _pounds,
              ),
              ProgressHistoryEntry(
                dateLabel: '15 nov',
                weightKg: 71,
                weeklyDiffKg: 0.02,
                units: _pounds,
              ),
            ],
          ),
        ),
      );

      expect(find.text('155.4 lb'), findsOneWidget);
      expect(find.text('\u22121.1 lb vs sem. ant.'), findsOneWidget);
      expect(find.text('Sin cambio'), findsOneWidget);
      expect(find.textContaining('kg'), findsNothing);
    });

    testWidgets('el historial se lee como una sola tarjeta con su resumen', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          const ProgressHistoryCard(
            status: ProgressSectionStatus.data,
            entries: [
              ProgressHistoryEntry(
                dateLabel: '22 nov',
                weightKg: 70.5,
                weeklyDiffKg: -0.5,
                note: 'Tras vacaciones',
                units: _pounds,
              ),
            ],
          ),
        ),
      );

      expect(
        find.bySemanticsLabel(
          '22 nov, 155.4 lb, \u22121.1 lb vs sem. ant., Tras vacaciones',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
