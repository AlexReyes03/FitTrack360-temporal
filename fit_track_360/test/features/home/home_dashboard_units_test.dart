import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
import 'package:fit_track_360/features/home/presentation/home_dashboard_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_dashboard.dart';

void main() {
  final fixedNow = DateTime(2026, 11, 19, 12, 0);

  HomeDashboardViewModel vmWith(UnitsPreference units) =>
      HomeDashboardViewModel(
        repository: FakeDashboardRepository(
          todayResult: sampleDashboard(metric: sampleMetric()),
        ),
        now: () => fixedNow,
        unitsPreference: units,
      );

  test('en kg muestra el peso del API sin convertir', () async {
    final vm = vmWith(UnitsPreference());
    await vm.load();

    expect(vm.metric.dataOrNull!.weightValue, '74.2');
    expect(vm.metric.dataOrNull!.unit, 'kg');
    vm.dispose();
  });

  test('con lb convierte la última métrica (74.2 kg → 163.6 lb)', () async {
    final units = UnitsPreference()
      ..update(const MeasurementUnits(weight: WeightUnit.lb));
    final vm = vmWith(units);
    await vm.load();

    expect(vm.metric.dataOrNull!.weightValue, '163.6');
    expect(vm.metric.dataOrNull!.unit, 'lb');
    vm.dispose();
  });

  test('cambiar la preferencia actualiza Inicio sin recargar', () async {
    final units = UnitsPreference();
    final repo = FakeDashboardRepository(
      todayResult: sampleDashboard(metric: sampleMetric()),
    );
    final vm = HomeDashboardViewModel(
      repository: repo,
      now: () => fixedNow,
      unitsPreference: units,
    );
    await vm.load();
    var notified = 0;
    vm.addListener(() => notified++);

    units.update(const MeasurementUnits(weight: WeightUnit.lb));

    expect(vm.metric.dataOrNull!.weightValue, '163.6');
    expect(vm.metric.dataOrNull!.unit, 'lb');
    expect(repo.todayCalls, 1);
    expect(notified, greaterThan(0));

    vm.dispose();
    units.update(MeasurementUnits.metric); // ya sin listener: no falla
  });

  test('pide la preferencia del perfil al crearse', () async {
    final source = _CountingSource();
    final units = UnitsPreference(source: source);
    final vm = vmWith(units);
    await Future<void>.delayed(Duration.zero);

    expect(source.calls, 1);
    expect(units.value.weight, WeightUnit.lb);
    vm.dispose();
  });

  test('QA-16 N-04: si arrancó sin backend, el pull-to-refresh recupera la '
      'unidad', () async {
    final source = _FlakyUnitsSource();
    final units = UnitsPreference(source: source);
    final vm = vmWith(units);
    await vm.load();
    await Future<void>.delayed(Duration.zero);

    // Sin perfil la unidad queda en kg (el métrico por defecto).
    expect(units.isLoaded, isFalse);
    expect(vm.metric.dataOrNull!.unit, 'kg');

    // Vuelve el backend: deslizar en Inicio vuelve a pedir la preferencia.
    source.fail = false;
    await vm.refresh();
    await Future<void>.delayed(Duration.zero);

    expect(units.isLoaded, isTrue);
    expect(vm.metric.dataOrNull!.weightValue, '163.6');
    expect(vm.metric.dataOrNull!.unit, 'lb');
    vm.dispose();
  });

  test('QA-16 N-04: «Reintentar» también la vuelve a pedir', () async {
    final source = _FlakyUnitsSource();
    final units = UnitsPreference(source: source);
    final vm = vmWith(units);
    await vm.load();
    await Future<void>.delayed(Duration.zero);
    final callsBefore = source.calls;

    source.fail = false;
    await vm.load();
    await Future<void>.delayed(Duration.zero);

    expect(source.calls, greaterThan(callsBefore));
    expect(vm.metric.dataOrNull!.unit, 'lb');
    vm.dispose();
  });
}

/// Perfil que falla mientras [fail] es `true` (la app arrancó sin backend).
class _FlakyUnitsSource implements UnitsPreferenceSource {
  bool fail = true;
  int calls = 0;

  @override
  Future<MeasurementUnits?> load() async {
    calls++;
    if (fail) throw Exception('sin backend');
    return const MeasurementUnits(weight: WeightUnit.lb);
  }
}

class _CountingSource implements UnitsPreferenceSource {
  int calls = 0;

  @override
  Future<MeasurementUnits?> load() async {
    calls++;
    return const MeasurementUnits(weight: WeightUnit.lb);
  }
}
