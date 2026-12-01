import 'package:fit_track_360/features/home/domain/dashboard_today.dart';
import 'package:fit_track_360/features/home/presentation/home_dashboard_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_dashboard.dart';

/// QA-07 (#294): «Última métrica» y la sesión usan el mismo formato de fecha
/// relativa («Hoy · 23:16»), construido con `AppFormat`.
void main() {
  final now = DateTime(2026, 11, 30, 23, 30);

  Future<HomeDashboardViewModel> load({
    required DateTime sessionAt,
    required DateTime metricAt,
  }) async {
    final vm = HomeDashboardViewModel(
      repository: FakeDashboardRepository(
        todayResult: sampleDashboard(
          session: DaySession(
            id: 's1',
            startedAt: sessionAt,
            endedAt: null,
            notes: null,
            isToday: sessionAt.day == now.day,
          ),
          metric: LatestBodyMetric(
            id: 'm1',
            measuredAt: metricAt,
            weightKg: 74.2,
            bodyFatPercent: null,
            waistCm: null,
          ),
        ),
      ),
      stepsSensor: FakeStepsSensor(),
      now: () => now,
    );
    await vm.load();
    addTearDown(vm.dispose);
    return vm;
  }

  test('hoy: «Hoy · H:MM» en ambos bloques', () async {
    final vm = await load(
      sessionAt: DateTime(2026, 11, 30, 23, 16),
      metricAt: DateTime(2026, 11, 30, 23, 19),
    );
    expect(vm.session.dataOrNull!.relativeDate, 'Hoy · 23:16');
    expect(vm.metric.dataOrNull!.recordedAtLabel, 'Hoy · 23:19');
  });

  test('ayer y hace días: mismo patrón con hora en 24 h', () async {
    final vm = await load(
      sessionAt: DateTime(2026, 11, 29, 7, 5),
      metricAt: DateTime(2026, 11, 27, 8, 0),
    );
    expect(vm.session.dataOrNull!.relativeDate, 'Ayer · 7:05');
    expect(vm.metric.dataOrNull!.recordedAtLabel, 'Hace 3 días · 8:00');
  });

  test('más de una semana: fecha larga y hora', () async {
    final vm = await load(
      sessionAt: DateTime(2026, 11, 10, 18, 30),
      metricAt: DateTime(2026, 11, 10, 18, 30),
    );
    expect(vm.session.dataOrNull!.relativeDate, '10 nov 2026 · 18:30');
    expect(vm.metric.dataOrNull!.recordedAtLabel, '10 nov 2026 · 18:30');
  });
}
