import 'package:flutter/foundation.dart';

import '../session_storage.dart';
import 'measurement_units.dart';

/// Origen de la preferencia de unidades (el perfil `GET /users/me`).
///
/// Vive en `core` como contrato; la implementación está en `settings/data`
/// para que `core` no dependa de una feature.
abstract class UnitsPreferenceSource {
  /// Unidades guardadas en el perfil, o null si no hay perfil.
  Future<MeasurementUnits?> load();
}

/// Fuente única de las unidades elegidas para toda la app.
///
/// Los ViewModels la escuchan para convertir al mostrar y al capturar; las
/// vistas nunca leen el perfil directamente. Empieza en métrico, lee el
/// perfil la primera vez que alguien la necesita ([ensureLoaded]) y Perfil
/// publica cada cambio guardado con [update] para que las pantallas abiertas
/// se actualicen sin reiniciar.
class UnitsPreference extends ChangeNotifier
    implements ValueListenable<MeasurementUnits> {
  UnitsPreference({this._source, ValueListenable<int>? sessionInvalidations})
    : _invalidations = sessionInvalidations {
    _invalidations?.addListener(reset);
  }

  UnitsPreferenceSource? _source;
  final ValueListenable<int>? _invalidations;

  MeasurementUnits _value = MeasurementUnits.metric;
  bool _loaded = false;
  Future<void>? _inFlight;

  /// Aumenta con cada [update]/[reset]; descarta lecturas que llegan tarde.
  int _version = 0;

  @override
  MeasurementUnits get value => _value;

  /// Ya se conoce la preferencia de la cuenta (leída del perfil o publicada
  /// por Perfil). Mientras sea `false`, [value] es el métrico por defecto y no
  /// la elección de la persona: no se debe capturar un peso nuevo con él
  /// (QA-16, N-04). Sin fuente (pruebas) no hay nada que esperar: el métrico
  /// es la preferencia.
  bool get isLoaded => _loaded || _source == null;

  /// Conecta la lectura del perfil (se configura al arrancar la app).
  set source(UnitsPreferenceSource? source) {
    _source = source;
    _loaded = false;
  }

  /// Lee el perfil si aún no se conoce la preferencia. Si falla se queda con
  /// el valor actual y lo reintenta en la siguiente llamada.
  ///
  /// QA-16 (N-04): las pantallas que muestran o capturan peso la vuelven a
  /// llamar en cada carga, pull-to-refresh, «Reintentar» y al recuperar la
  /// conexión; si la app arrancó sin backend, la unidad se corrige sola en
  /// cuanto el perfil responde.
  Future<void> ensureLoaded() {
    if (_loaded || _source == null) return Future.value();
    return _inFlight ??= _load().whenComplete(() => _inFlight = null);
  }

  Future<void> _load() async {
    final source = _source;
    if (source == null) return;
    final version = _version;
    try {
      final units = await source.load();
      if (version != _version) return;
      _loaded = true;
      _set(units ?? MeasurementUnits.metric);
    } catch (_) {
      // Sin perfil disponible se muestran unidades métricas.
    }
  }

  /// Publica la preferencia recién leída o guardada en Perfil.
  void update(MeasurementUnits units) {
    _version++;
    _loaded = true;
    _set(units);
  }

  /// Vuelve a métrico al cerrar o expirar la sesión (otra cuenta puede
  /// preferir otras unidades).
  void reset() {
    _version++;
    _loaded = false;
    _set(MeasurementUnits.metric);
  }

  void _set(MeasurementUnits units) {
    if (units == _value) return;
    _value = units;
    notifyListeners();
  }

  @override
  void dispose() {
    _invalidations?.removeListener(reset);
    super.dispose();
  }
}

/// Instancia de la app. `main.dart` conecta su [UnitsPreference.source]; en
/// pruebas queda sin fuente (métrico) salvo que se inyecte otra.
UnitsPreference appUnitsPreference = UnitsPreference(
  sessionInvalidations: appSessionInvalidations,
);
