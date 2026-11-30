import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app/app.dart';
import 'core/session_storage.dart';
import 'features/notifications/data/firebase_push_message_source.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  registerPushBackgroundHandler();
  appSessionStorage = FirebaseSessionStorage();
  runApp(const FitTrackApp());
}
