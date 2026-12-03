import 'dart:async';

import 'package:fit_track_360/core/network/connectivity_service.dart';
import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
import 'package:fit_track_360/features/auth/data/auth_api.dart';
import 'package:fit_track_360/features/progress/domain/body_metric.dart';
import 'package:fit_track_360/features/progress/domain/progress_metric_errors.dart';
import 'package:fit_track_360/features/progress/presentation/progress_shell_page.dart';
import 'package:fit_track_360/features/progress/presentation/progress_view_model.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import 'support/fake_progress_metrics_repository.dart';
import 'support/fake_progress_photos_repository.dart';

const _pounds = MeasurementUnits(weight: WeightUnit.lb);
final DateTime _now = DateTime.utc(2026, 12, 3, 12);

/// Perfil que falla mientras [fail] es `true` (la app arrancó sin backend).
class _FlakyUnitsSource implements UnitsPreferenceSource {
  _FlakyUnitsSource({this.units = _pounds});

  final MeasurementUnits units;
  bool fail = true;
  int calls = 0;

  @override
  Future<MeasurementUnits?> load() async {
    calls++;
    if (fail) throw http.ClientException('sin backend');
    return units;
  }
}

class _FakeConnectivity implements ConnectivityService {
  final _controller = StreamController<bool>.broadcast();

  void emit(bool online) => _controller.add(online);

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  @override
  Future<bool> isOnline() async => true;
}

FakeProgressMetricsRepository _metrics() => FakeProgressMetricsRepository(
  series: ProgressSeries(
    from: null,
    to: null,
    count: 1,
    latest: null,
    points: [sampleSeriesPoint(id: 'a', measuredAt: _now, weightKg: 75.6)],
  ),
  history: [sampleBodyMetric(id: 'a', measuredAt: _now, weightKg: 75.6)],
);

ProgressViewModel _vm(
  UnitsPreference units,
  FakeProgressMetricsRepository metrics,
) => ProgressViewModel(
  unitsPreference: units,
  photos: FakeProgressPhotosRepository(),
  metrics: metrics,
  clock: () => _now,
);

const _draft = ProgressCheckInDraft(
  weightKg: 75.6,
  notesText: '',
  hasPhotoSelected: false,
);

void main() {
  group('QA-16 N-04: unidad de peso tras arrancar sin backend', () {
    test('el pull-to-refresh de Progreso vuelve a pedir la unidad', () async {
      final source = _FlakyUnitsSource();
      final units = UnitsPreference(source: source);
      final vm = _vm(units, _metrics());
      addTearDown(vm.dispose);
      await vm.reloadMetrics();
      await Future<void>.delayed(Duration.zero);
      expect(vm.units.weight, WeightUnit.kg);

      source.fail = false;
      await vm.refreshMetrics();
      await Future<void>.delayed(Duration.zero);

      expect(units.isLoaded, isTrue);
      expect(vm.units, _pounds);
      expect(vm.chartData.units, _pounds);
    });

    test('sin poder confirmar la unidad no guarda la medición', () async {
      final units = UnitsPreference(source: _FlakyUnitsSource());
      final metrics = _metrics();
      final vm = _vm(units, metrics);
      addTearDown(vm.dispose);
      await vm.reloadMetrics();

      await vm.submitCheckIn(_draft);

      expect(metrics.created, isEmpty);
      expect(vm.checkInFeedback, progressUnitsUnknownMessage);
      expect(vm.checkInFeedbackTone, ProgressFeedbackTone.error);
      expect(vm.checkInSavedCount, 0);
    });

    test('si la unidad resulta ser lb, avisa y no guarda los «kg» '
        'capturados', () async {
      final source = _FlakyUnitsSource();
      final units = UnitsPreference(source: source);
      final metrics = _metrics();
      final vm = _vm(units, metrics);
      addTearDown(vm.dispose);
      await vm.reloadMetrics();
      expect(vm.chartData.units.weight, WeightUnit.kg);

      // Volvió el backend justo al guardar: el formulario estaba en kg.
      source.fail = false;
      await vm.submitCheckIn(_draft);

      expect(metrics.created, isEmpty);
      expect(vm.checkInFeedback, progressUnitsChangedMessage(_pounds));
      expect(vm.checkInFeedback, contains('lb'));
      expect(vm.checkInFeedbackTone, ProgressFeedbackTone.warning);
      // El formulario ya muestra la unidad correcta para volver a guardar.
      expect(vm.chartData.units, _pounds);

      await vm.submitCheckIn(_draft);
      expect(metrics.created, hasLength(1));
    });

    test('si la unidad confirmada es la misma, guarda sin avisos', () async {
      final source = _FlakyUnitsSource(units: MeasurementUnits.metric);
      final units = UnitsPreference(source: source);
      final metrics = _metrics();
      final vm = _vm(units, metrics);
      addTearDown(vm.dispose);
      await vm.reloadMetrics();

      source.fail = false;
      await vm.submitCheckIn(_draft);

      expect(metrics.created, hasLength(1));
      expect(vm.checkInFeedback, 'Medición registrada correctamente.');
    });
  });

  group('QA-16 N-03: Progreso se recupera solo', () {
    test('recover() repite la carga que falló', () async {
      final metrics = _metrics()
        ..seriesError = http.ClientException('sin backend');
      final vm = _vm(UnitsPreference(), metrics);
      addTearDown(vm.dispose);
      await vm.reloadMetrics();
      expect(vm.hasLoadError, isTrue);
      expect(vm.loadErrorMessage, apiNetworkErrorMessage);

      metrics.seriesError = null;
      await vm.recover();

      expect(vm.hasLoadError, isFalse);
      expect(vm.chartStatus, ProgressSectionStatus.data);
    });

    test('recover() sin error no vuelve a pedir las métricas', () async {
      final metrics = _metrics();
      final vm = _vm(UnitsPreference(), metrics);
      addTearDown(vm.dispose);
      await vm.reloadMetrics();
      final requests = metrics.seriesRequests.length;

      await vm.recover();

      expect(metrics.seriesRequests.length, requests);
    });

    test('un error de métricas conserva su mensaje ya mapeado', () {
      expect(
        describeProgressError(
          const ProgressMetricRequestException(apiUnavailableMessage),
        ),
        apiUnavailableMessage,
      );
      expect(describeProgressError(Exception('x')), apiNetworkErrorMessage);
    });

    testWidgets('al volver la conexión recarga sin tocar «Reintentar» y usa '
        'el texto del glosario', (tester) async {
      tester.view.physicalSize = const Size(1200, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final metrics = _metrics()
        ..seriesError = http.ClientException('sin backend');
      final vm = _vm(UnitsPreference(), metrics);
      addTearDown(vm.dispose);
      final connectivity = _FakeConnectivity();

      await tester.pumpWidget(
        MaterialApp(
          home: ProgressShellPage(
            viewModel: vm,
            connectivityService: connectivity,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(apiNetworkErrorMessage), findsNWidgets(2));
      expect(
        find.text('No se pudo cargar la gráfica de evolución.'),
        findsNothing,
      );

      metrics.seriesError = null;
      connectivity.emit(true);
      await tester.pumpAndSettle();

      expect(vm.chartStatus, ProgressSectionStatus.data);
      expect(find.text(apiNetworkErrorMessage), findsNothing);
    });

    testWidgets('al volver a la pestaña Progreso repite la carga fallida', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final metrics = _metrics()
        ..seriesError = http.ClientException('sin backend');
      final vm = _vm(UnitsPreference(), metrics);
      addTearDown(vm.dispose);
      final router = GoRouter(
        initialLocation: progressRoute,
        routes: [
          GoRoute(
            path: progressRoute,
            builder: (context, state) => ProgressShellPage(
              viewModel: vm,
              connectivityService: _FakeConnectivity(),
            ),
            routes: [
              GoRoute(
                path: 'otra',
                builder: (context, state) =>
                    const Scaffold(body: Text('Otra pestaña')),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(vm.hasLoadError, isTrue);

      router.go('$progressRoute/otra');
      await tester.pumpAndSettle();
      metrics.seriesError = null;
      router.go(progressRoute);
      await tester.pumpAndSettle();

      expect(vm.hasLoadError, isFalse);
      expect(vm.chartStatus, ProgressSectionStatus.data);
    });
  });
}
