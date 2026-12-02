import 'dart:async';

import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const _imperial = MeasurementUnits(
  weight: WeightUnit.lb,
  distance: DistanceUnit.mi,
);

class _FakeSource implements UnitsPreferenceSource {
  _FakeSource(this.result);

  MeasurementUnits? result;
  Object? error;
  int calls = 0;
  Completer<void>? gate;

  @override
  Future<MeasurementUnits?> load() async {
    calls++;
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    return result;
  }
}

void main() {
  test('sin fuente queda en métrico', () async {
    final preference = UnitsPreference();
    await preference.ensureLoaded();
    expect(preference.value, MeasurementUnits.metric);
  });

  test('ensureLoaded lee el perfil una sola vez y notifica', () async {
    final source = _FakeSource(_imperial);
    final preference = UnitsPreference(source: source);
    var notified = 0;
    preference.addListener(() => notified++);

    await Future.wait([preference.ensureLoaded(), preference.ensureLoaded()]);
    await preference.ensureLoaded();

    expect(preference.value, _imperial);
    expect(source.calls, 1);
    expect(notified, 1);
  });

  test('si la lectura falla conserva el valor y reintenta después', () async {
    final source = _FakeSource(_imperial)..error = Exception('red');
    final preference = UnitsPreference(source: source);

    await preference.ensureLoaded();
    expect(preference.value, MeasurementUnits.metric);

    source.error = null;
    await preference.ensureLoaded();
    expect(preference.value, _imperial);
    expect(source.calls, 2);
  });

  test('perfil nulo deja métrico', () async {
    final preference = UnitsPreference(source: _FakeSource(null));
    await preference.ensureLoaded();
    expect(preference.value, MeasurementUnits.metric);
  });

  test('update publica el cambio sin volver a leer el perfil', () async {
    final source = _FakeSource(MeasurementUnits.metric);
    final preference = UnitsPreference(source: source);
    var notified = 0;
    preference.addListener(() => notified++);

    preference.update(_imperial);
    await preference.ensureLoaded();
    preference.update(_imperial); // mismo valor: no notifica de nuevo

    expect(preference.value, _imperial);
    expect(source.calls, 0);
    expect(notified, 1);
  });

  test('una lectura vieja no pisa un update posterior', () async {
    final source = _FakeSource(MeasurementUnits.metric)..gate = Completer();
    final preference = UnitsPreference(source: source);

    final pending = preference.ensureLoaded();
    preference.update(_imperial);
    source.gate!.complete();
    await pending;

    expect(preference.value, _imperial);
  });

  test('al invalidarse la sesión vuelve a métrico y relee', () async {
    final invalidations = ValueNotifier<int>(0);
    final source = _FakeSource(_imperial);
    final preference = UnitsPreference(
      source: source,
      sessionInvalidations: invalidations,
    );
    await preference.ensureLoaded();
    expect(preference.value, _imperial);

    invalidations.value++;
    expect(preference.value, MeasurementUnits.metric);

    source.result = MeasurementUnits.metric;
    await preference.ensureLoaded();
    expect(source.calls, 2);
    preference.dispose();
  });
}
