import 'package:fit_track_360/core/widgets/app_refresh_indicator.dart';
import 'package:fit_track_360/features/progress/presentation/progress_page.dart';
import 'package:fit_track_360/features/progress/presentation/progress_view_model.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_progress_metrics_repository.dart';
import 'support/fake_progress_photos_repository.dart';

import 'package:fit_track_360/features/progress/domain/body_metric.dart';

/// QA-11 (H-15): Progreso se actualiza jalando hacia abajo (UX-03).
void main() {
  final now = DateTime.utc(2026, 11, 22, 12);

  ProgressViewModel vmWith(FakeProgressMetricsRepository metrics) =>
      ProgressViewModel(
        photos: FakeProgressPhotosRepository(),
        metrics: metrics,
        clock: () => now,
      );

  FakeProgressMetricsRepository withOneMetric() =>
      FakeProgressMetricsRepository(
        series: ProgressSeries(
          from: null,
          to: null,
          count: 1,
          latest: null,
          points: [
            sampleSeriesPoint(
              measuredAt: DateTime.utc(2026, 11, 22, 8),
              weightKg: 71,
            ),
          ],
        ),
        history: [
          sampleBodyMetric(
            measuredAt: DateTime.utc(2026, 11, 22, 8),
            weightKg: 71,
          ),
        ],
      );

  group('ProgressViewModel.refreshMetrics', () {
    test('trae un check-in nuevo sin pasar por «cargando»', () async {
      final metrics = FakeProgressMetricsRepository();
      final vm = vmWith(metrics);
      addTearDown(vm.dispose);
      await vm.reloadMetrics();
      expect(vm.historyStatus, ProgressSectionStatus.empty);

      final fresh = withOneMetric();
      metrics
        ..series = fresh.series
        ..history = fresh.history;
      final statuses = <ProgressSectionStatus>[];
      vm.addListener(() => statuses.add(vm.historyStatus));

      expect(await vm.refreshMetrics(), isTrue);
      expect(vm.historyStatus, ProgressSectionStatus.data);
      expect(vm.historyEntries, hasLength(1));
      expect(statuses, isNot(contains(ProgressSectionStatus.loading)));
    });

    test('si falla conserva lo que se veía y avisa', () async {
      final metrics = withOneMetric();
      final vm = vmWith(metrics);
      addTearDown(vm.dispose);
      await vm.reloadMetrics();
      expect(vm.historyStatus, ProgressSectionStatus.data);

      metrics.seriesError = Exception('sin red');
      expect(await vm.refreshMetrics(), isFalse);
      expect(vm.chartStatus, ProgressSectionStatus.data);
      expect(vm.historyStatus, ProgressSectionStatus.data);
      expect(vm.historyEntries, hasLength(1));
    });
  });

  testWidgets('la vista usa el pull-to-refresh común y llama a onRefresh', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      MaterialApp(home: ProgressPage(onRefresh: () async => refreshes++)),
    );

    expect(find.byType(AppRefreshIndicator), findsOneWidget);
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(refreshes, 1);
  });

  testWidgets('sin onRefresh no hay pull-to-refresh', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ProgressPage()));
    expect(find.byType(AppRefreshIndicator), findsNothing);
  });
}
