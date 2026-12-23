import 'package:captains_call/app_check.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a release build uses the store’s check, never a debug token', () {
    expect(androidCheck(release: true), isA<AndroidPlayIntegrityProvider>());
    expect(androidCheck(release: false), isA<AndroidDebugProvider>());
    expect(appleCheck(release: true), isA<AppleAppAttestWithDeviceCheckFallbackProvider>());
    expect(appleCheck(release: false), isA<AppleDebugProvider>());
  });

  test('no Firebase: the app still opens', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await startAppCheck();
  });
}
