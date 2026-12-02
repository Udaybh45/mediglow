import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_service.dart';

/// Handles Firebase Email & Password authentication for MediGlow (Patient & Doctor).
class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseService? firebaseService})
    : _auth = auth ?? FirebaseAuth.instance,
      _firebaseService = firebaseService ?? FirebaseService();

  /// Prevents HomeShell from racing with RegisterScreen's initial profile write.
  static Completer<void>? activeRegistrationLock;

  final FirebaseAuth _auth;
  final FirebaseService _firebaseService;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final UserCredential credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      if (credential.user != null) {
        await _firebaseService.ensureUserAndDeviceInitialized(
          uid: credential.user!.uid,
          email: credential.user!.email ?? email.trim(),
          name: credential.user!.displayName,
        );
      }
      return credential;
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e));
    }
  }

  Future<UserCredential> register({
    required String name,
    required String email,
    required String password,
    String role = 'patient',
    String specialization = 'General Physician',
    String age = '',
    String phone = '',
    String bloodGroup = '',
    String medicalNotes = '',
    List<int> availableDays = const <int>[1, 2, 3, 4, 5],
  }) async {
    final Completer<void> lock = Completer<void>();
    activeRegistrationLock = lock;
    try {
      final UserCredential credential = await _auth
          .createUserWithEmailAndPassword(
            email: email.trim(),
            password: password,
          );
      final User? user = credential.user;
      if (user != null) {
        await user.updateDisplayName(name.trim());
        await _firebaseService.ensureUserAndDeviceInitialized(
          uid: user.uid,
          email: email.trim(),
          name: name.trim(),
          role: role,
          specialization: specialization,
          age: age,
          phone: phone,
          bloodGroup: bloodGroup,
          medicalNotes: medicalNotes,
          availableDays: availableDays,
        );
      }
      return credential;
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e));
    } catch (e) {
      final String msg = e.toString();
      if (msg.contains('permission-denied') ||
          msg.contains('Permission denied')) {
        throw Exception(
          'Firebase Database Permission Denied: Please publish firebase/database.rules.json in Firebase Console -> Realtime Database -> Rules.',
        );
      }
      rethrow;
    } finally {
      if (!lock.isCompleted) {
        lock.complete();
      }
      if (identical(activeRegistrationLock, lock)) {
        activeRegistrationLock = null;
      }
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e));
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }

  String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account already exists with this email.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection.';
      default:
        return e.message ?? 'Authentication failed. Please try again.';
    }
  }
}
