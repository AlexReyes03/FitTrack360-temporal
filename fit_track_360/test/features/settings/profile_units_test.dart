import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/core/units/units_preference.dart';
import 'package:fit_track_360/features/auth/data/logout_service.dart';
import 'package:fit_track_360/features/settings/data/profile_units_source.dart';
import 'package:fit_track_360/features/settings/domain/user_profile.dart';
import 'package:fit_track_360/features/settings/presentation/profile_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const _imperial = MeasurementUnits(
  weight: WeightUnit.lb,
  distance: DistanceUnit.mi,
);

UserProfile _profileWith(UserPreferences preferences) => UserProfile(
  id: sampleProfile.id,
  email: sampleProfile.email,
  username: sampleProfile.username,
  displayName: sampleProfile.displayName,
  goals: sampleProfile.goals,
  preferences: preferences,
);

ProfileViewModel _vm(FakeProfileRepository repository, UnitsPreference units) {
  final storage = FakeSessionStorage();
  return ProfileViewModel(
    profileRepository: repository,
    reminderService: FakeReminderService(),
    biometricService: FakeBiometricService(),
    logoutService: LogoutService(
      storage: storage,
      revoke: ({required idToken}) async {},
    ),
    exportSharer: FakeExportSharer(),
    unitsPreference: units,
  );
}

void main() {
  test('UserPreferences.units refleja la preferencia del perfil', () {
    expect(samplePreferences.units, MeasurementUnits.metric);
    expect(
      samplePreferences
          .copyWith(weightUnit: WeightUnit.lb, distanceUnit: DistanceUnit.mi)
          .units,
      _imperial,
    );
  });

  test('ProfileUnitsSource lee las unidades de /users/me', () async {
    final repository = FakeProfileRepository(
      profile: _profileWith(
        samplePreferences.copyWith(weightUnit: WeightUnit.lb),
      ),
    );
    final units = await ProfileUnitsSource(repository).load();
    expect(units, const MeasurementUnits(weight: WeightUnit.lb));
  });

  test('ProfileUnitsSource devuelve null sin perfil', () async {
    final repository = FakeProfileRepository()..profile = null;
    expect(await ProfileUnitsSource(repository).load(), isNull);
  });

  test('Perfil publica las unidades al cargar', () async {
    final units = UnitsPreference();
    final repository = FakeProfileRepository(
      profile: _profileWith(
        samplePreferences.copyWith(
          weightUnit: WeightUnit.lb,
          distanceUnit: DistanceUnit.mi,
        ),
      ),
    );
    await _vm(repository, units).load();
    expect(units.value, _imperial);
  });

  test('Perfil publica las unidades al guardar sin reiniciar', () async {
    final units = UnitsPreference();
    final repository = _LbAfterPatchRepository();
    final vm = _vm(repository, units);
    await vm.load();
    expect(units.value, MeasurementUnits.metric);

    var notified = 0;
    units.addListener(() => notified++);
    await vm.setBiometric(false);

    expect(units.value.weight, WeightUnit.lb);
    expect(notified, 1);
  });

  test('si el guardado falla no cambia las unidades', () async {
    final units = UnitsPreference();
    final repository = _LbAfterPatchRepository();
    final vm = _vm(repository, units);
    await vm.load();
    repository.updateError = Exception('500');

    await vm.setBiometric(false);

    expect(units.value, MeasurementUnits.metric);
  });
}

/// El PATCH responde con el perfil en libras, como si se hubiera elegido lb.
class _LbAfterPatchRepository extends FakeProfileRepository {
  @override
  Future<UserProfile> updateProfile(ProfileUpdate update) async {
    await super.updateProfile(update);
    profile = _profileWith(
      profile!.preferences.copyWith(weightUnit: WeightUnit.lb),
    );
    return profile!;
  }
}
