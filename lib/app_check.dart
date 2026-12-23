import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// App Check proves to Firebase that a call comes from this app, installed from the store, and not from a script.
/// The Firebase packages then add its token to every call by themselves. The server refuses calls without one only
/// once ENFORCE_APP_CHECK (functions/src/cc/caller.ts) is on. Setup steps: PLAY_STORE_GUIDE.md, App Check.
///
/// Debug and profile builds can't pass the store's check, so they use a debug token: it is printed in the log on the
/// first run, and works once it is added in the Firebase console (App Check → Apps → Manage debug tokens).
///
/// Call it right after Firebase.initializeApp, before anything else uses Firebase. It never stops the app from opening.
Future<void> startAppCheck() async {
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: androidCheck(release: kReleaseMode),
      providerApple: appleCheck(release: kReleaseMode),
    );
  } catch (e) {
    debugPrint('App Check did not start: $e');
  }
}

AndroidAppCheckProvider androidCheck({required bool release}) =>
    release ? const AndroidPlayIntegrityProvider() : const AndroidDebugProvider();

AppleAppCheckProvider appleCheck({required bool release}) =>
    release ? const AppleAppAttestWithDeviceCheckFallbackProvider() : const AppleDebugProvider();
