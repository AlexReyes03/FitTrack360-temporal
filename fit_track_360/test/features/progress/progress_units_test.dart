import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
import 'package:fit_track_360/features/progress/domain/body_metric.dart';
import 'package:fit_track_360/features/progress/presentation/progress_view_model.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_checkin_card.dart';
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

      expect(metrics.created.single.weightKg, 68.04);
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
      await tester.ensureVisible(find.text('Guardar check-in'));
      await tester.tap(find.text('Guardar check-in'));
      await tester.pump();

      expect(submitted?.weightKg, 68.04);
    });

    testWidgets('el check-in en lb avisa el rango en libras', (tester) async {
      await tester.pumpWidget(
        _wrap(ProgressCheckInCard(units: _pounds, onSubmit: (_) {})),
      );
      await tester.enterText(
        find.byKey(const Key('checkin-weight-field')),
        '30',
      );
      await tester.ensureVisible(find.text('Guardar check-in'));
      await tester.tap(find.text('Guardar check-in'));
      await tester.pump();

      expect(
        find.text('Ingresa un peso válido entre 44.1 y 1102.3 lb.'),
        findsOneWidget,
      );
    });
  });
}
