import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

class GoogleDriveAuthException implements Exception {
  const GoogleDriveAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GoogleAuthService {
  GoogleAuthService._();

  static final instance = GoogleAuthService._();

  static const driveAppDataScope =
      'https://www.googleapis.com/auth/drive.appdata';

  FirebaseAuth get _firebaseAuth {
    if (Firebase.apps.isEmpty) {
      throw const GoogleDriveAuthException(
        'Google account connection is unavailable on this device.',
      );
    }
    return FirebaseAuth.instance;
  }
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  bool _googleSignInInitialized = false;

  Stream<User?> get authStateChanges {
    if (Firebase.apps.isEmpty) {
      return const Stream<User?>.empty();
    }
    return _firebaseAuth.authStateChanges();
  }

  User? get currentUser {
    if (Firebase.apps.isEmpty) {
      return null;
    }
    try {
      return _firebaseAuth.currentUser;
    } on Object {
      return null;
    }
  }

  /// Returns a Drive app-data access token, or null when the user declines
  /// or [interactive] is false and no grant exists yet.
  Future<String?> driveAccessToken({required bool interactive}) async {
    await _initializeGoogleSignIn();
    try {
      var account = await _googleSignIn.attemptLightweightAuthentication();
      if (account == null && interactive) {
        if (!_googleSignIn.supportsAuthenticate()) {
          throw const GoogleDriveAuthException(
            'Google sign-in is not supported on this device.',
          );
        }
        account = await _googleSignIn.authenticate();
      }
      if (account == null) {
        return null;
      }

      final firebaseGoogleUid = _firebaseGoogleUid();
      if (firebaseGoogleUid != null && firebaseGoogleUid != account.id) {
        throw const GoogleDriveAuthException(
          'Sign in with the same Google account you use for Total Reminders.',
        );
      }

      final client = account.authorizationClient;
      var authorization = await client.authorizationForScopes([
        driveAppDataScope,
      ]);
      if (authorization == null && interactive) {
        authorization = await client.authorizeScopes([driveAppDataScope]);
      }
      return authorization?.accessToken;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      throw const GoogleDriveAuthException(
        'Google Drive authorization failed. Try connecting again.',
      );
    }
  }

  Future<void> clearDriveAccessToken(String accessToken) async {
    await _initializeGoogleSignIn();
    await _googleSignIn.authorizationClient.clearAuthorizationToken(
      accessToken: accessToken,
    );
  }

  String? _firebaseGoogleUid() {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      return null;
    }
    for (final provider in user.providerData) {
      if (provider.providerId == 'google.com') {
        return provider.uid;
      }
    }
    return null;
  }

  Future<UserCredential?> signInWithGoogle() async {
    await _initializeGoogleSignIn();

    try {
      final googleUser = await _googleSignIn.authenticate();
      final googleAuth = googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );
      return await _firebaseAuth.signInWithCredential(credential);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      rethrow;
    }
  }

  Future<void> signOut() async {
    await _firebaseAuth.signOut();
    await _initializeGoogleSignIn();
    await _googleSignIn.signOut();
  }

  Future<void> _initializeGoogleSignIn() async {
    if (_googleSignInInitialized) {
      return;
    }
    await _googleSignIn.initialize();
    _googleSignInInitialized = true;
  }
}
