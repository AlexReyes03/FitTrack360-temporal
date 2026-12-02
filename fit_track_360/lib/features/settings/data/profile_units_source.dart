import '../../../core/units/measurement_units.dart';
import '../../../core/units/units_preference.dart';
import '../domain/profile_repository.dart';

/// Lee la preferencia de unidades del perfil (`GET /api/v1/users/me`).
class ProfileUnitsSource implements UnitsPreferenceSource {
  ProfileUnitsSource(this._repository);

  final ProfileRepository _repository;

  @override
  Future<MeasurementUnits?> load() async =>
      (await _repository.fetchProfile())?.preferences.units;
}
