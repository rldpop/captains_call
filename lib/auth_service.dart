import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

Future<UserCredential?> signInWithGoogle() async {
  final g = await GoogleSignIn().signIn();
  if (g == null) return null; // user cancelled
  final ga = await g.authentication;
  final cred = GoogleAuthProvider.credential(
    accessToken: ga.accessToken, idToken: ga.idToken);

  final auth = FirebaseAuth.instance;
  final user = auth.currentUser;

  if (user != null && user.isAnonymous) {
    try {
      return await user.linkWithCredential(cred);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'credential-already-in-use' || e.code == 'email-already-in-use') {
        return await auth.signInWithCredential(e.credential ?? cred);
      }
      rethrow;
    }
  }
  return await auth.signInWithCredential(cred);
}