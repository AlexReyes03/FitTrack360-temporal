import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app/app.dart';
import 'core/network/api_client.dart';
import 'core/session_storage.dart';
import 'core/units/units_preference.dart';
import 'features/notifications/data/firebase_push_message_source.dart';
import 'features/settings/data/profile_api_repository.dart';
import 'features/settings/data/profile_units_source.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  registerPushBackgroundHandler();
  appSessionStorage = FirebaseSessionStorage();
  // Unidades kg/lb y km/mi: se leen del perfil la primera vez que una
  // pantalla las necesita (UX-14).
  appUnitsPreference.source = ProfileUnitsSource(
    ProfileApiRepository(ApiClient()),
  );
  runApp(const FitTrackApp());
}
