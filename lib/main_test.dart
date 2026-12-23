import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app_check.dart';
import 'screens/backend_test_screen.dart';

// Run with:  flutter run -t lib/main_test.dart
// On Android this works without firebase_options.dart because google-services.json
// is already set up. If you later run `flutterfire configure`, pass the generated
// options: Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await startAppCheck();
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: BackendTestScreen(),
  ));
}
