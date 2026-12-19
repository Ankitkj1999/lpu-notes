import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/app_user.dart';

class AuthService {
  AuthService();

  bool _googleInitialized = false;

  Future<void> initialize() async {
    if (!AppConfig.isFirebaseConfigured) return;
    if (!kIsWeb && !_googleInitialized) {
      await GoogleSignIn.instance.initialize(
        serverClientId: AppConfig.googleServerClientId.isNotEmpty
            ? AppConfig.googleServerClientId
            : null,
      );
      _googleInitialized = true;
    }
  }

  Stream<AppUser> watchCurrentUser() {
    if (!AppConfig.isFirebaseConfigured) {
      return Stream.value(AppUser.guest);
    }

    return FirebaseAuth.instance.authStateChanges().asyncExpand((fbUser) {
      if (fbUser == null) {
        return Stream.value(AppUser.guest);
      }
      return _ensureAndWatchProfile(fbUser);
    });
  }

  Stream<AppUser> _ensureAndWatchProfile(User fbUser) async* {
    final docRef =
        FirebaseFirestore.instance.collection('users').doc(fbUser.uid);
    final email = fbUser.email ?? '';
    final isLpu = fbUser.emailVerified &&
        RegExp(r'^[^@]+@(lpu\.in|lpu\.co\.in)$', caseSensitive: false)
            .hasMatch(email);

    try {
      final snap = await docRef.get();
      if (!snap.exists) {
        final rawPhoto = fbUser.photoURL?.trim();
        final safePhoto =
            (rawPhoto != null && rawPhoto.startsWith('http')) ? rawPhoto : null;
        final safeName = (fbUser.displayName?.trim().isNotEmpty ?? false)
            ? fbUser.displayName!.trim()
            : 'LPU Student';
        await docRef.set({
          'uid': fbUser.uid,
          'email': email,
          'displayName': safeName,
          'photoUrl': safePhoto,
          'isLpuVerified': isLpu,
          'role': 'student',
          'moderatedNodeIds': <String>[],
          'isAlumni': false,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {
      // Fallback safely to minimal auth identity if Firestore read/create is offline
    }

    yield* docRef.snapshots().map((snap) {
      final data = snap.data();
      if (data == null) {
        return AppUser(
          uid: fbUser.uid,
          email: email,
          displayName: fbUser.displayName ?? 'LPU Student',
          photoUrl: fbUser.photoURL,
          isLpuVerified: isLpu,
          role: UserRole.student,
        );
      }
      return AppUser.fromMap(data);
    });
  }

  Future<AppUser?> signInWithGoogle() async {
    if (!AppConfig.isFirebaseConfigured) {
      return null;
    }

    await initialize();

    if (kIsWeb) {
      final provider = GoogleAuthProvider();
      provider.setCustomParameters({'prompt': 'select_account'});
      final cred = await FirebaseAuth.instance.signInWithPopup(provider);
      final user = cred.user;
      if (user == null) return null;
      return AppUser(
        uid: user.uid,
        email: user.email ?? '',
        displayName: user.displayName ?? 'LPU Student',
        photoUrl: user.photoURL,
        role: UserRole.student,
      );
    }

    final googleUser = await GoogleSignIn.instance.authenticate();
    final googleAuth = googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
    );
    final cred = await FirebaseAuth.instance.signInWithCredential(credential);
    final user = cred.user;
    if (user == null) return null;
    return AppUser(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName ?? 'LPU Student',
      photoUrl: user.photoURL,
      role: UserRole.student,
    );
  }

  Future<String?> getIdToken({bool forceRefresh = false}) async {
    if (!AppConfig.isFirebaseConfigured) return null;
    return FirebaseAuth.instance.currentUser?.getIdToken(forceRefresh);
  }

  Future<void> updateAcademicPreferences({
    required String uid,
    String? programNodeId,
    String? schemeNodeId,
    int? semester,
    List<String>? savedCourseCodes,
  }) async {
    if (!AppConfig.isFirebaseConfigured) return;
    await FirebaseFirestore.instance.collection('users').doc(uid).update({
      if (programNodeId != null) 'programNodeId': programNodeId,
      if (schemeNodeId != null) 'schemeNodeId': schemeNodeId,
      if (semester != null) 'semester': semester,
      if (savedCourseCodes != null)
        'savedCourseCodes': savedCourseCodes.take(50).toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> signOut() async {
    if (!AppConfig.isFirebaseConfigured) return;
    if (!kIsWeb) {
      await GoogleSignIn.instance.signOut();
    }
    await FirebaseAuth.instance.signOut();
  }

  Future<void> deleteAccount() async {
    if (!AppConfig.isFirebaseConfigured) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final uid = user.uid;

    Future<void> deleteProfileDocs() async {
      final userRef = FirebaseFirestore.instance.collection('users').doc(uid);
      final bookmarks = await userRef.collection('bookmarks').limit(100).get();
      for (final doc in bookmarks.docs) {
        await doc.reference.delete();
      }
      await userRef.delete();
    }

    try {
      await deleteProfileDocs();
    } catch (_) {
      // Proceed to auth deletion if offline or already cleaned up.
    }

    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      if (e.code != 'requires-recent-login') rethrow;
      await initialize();
      if (kIsWeb) {
        final provider = GoogleAuthProvider();
        provider.setCustomParameters({'prompt': 'select_account'});
        await user.reauthenticateWithPopup(provider);
      } else {
        final googleUser = await GoogleSignIn.instance.authenticate();
        final googleAuth = googleUser.authentication;
        final credential = GoogleAuthProvider.credential(
          idToken: googleAuth.idToken,
        );
        await user.reauthenticateWithCredential(credential);
      }
      try {
        await deleteProfileDocs();
      } catch (_) {}
      await user.delete();
    }

    if (!kIsWeb) {
      await GoogleSignIn.instance.signOut();
    }
  }
}
