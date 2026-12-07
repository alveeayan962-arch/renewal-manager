import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'db.dart';
import 'utils.dart';

/// Google sign-in + automatic backup to the user's own Firebase project.
/// The whole backup is encrypted (AES-256-GCM) before it leaves the phone.
class Cloud {
  static const FirebaseOptions _options = FirebaseOptions(
    apiKey: 'AIzaSyDQfaFyMEMb8qVc-daU3FTXLA39bvA0Ys4',
    appId: '1:338361744921:android:0792826736b17bf288f488',
    messagingSenderId: '338361744921',
    projectId: 'renewals-29ce4',
    storageBucket: 'renewals-29ce4.firebasestorage.app',
  );
  static const String _webClientId =
      '338361744921-q5vfmk3spkha4q6rb492vihb9l1am45n.apps.googleusercontent.com';

  static bool ready = false;
  static bool busy = false;
  static DateTime? lastBackup;
  static String? lastError;

  /// Screens listen to this to refresh sign-in / backup status.
  static final ValueNotifier<int> status = ValueNotifier<int>(0);
  static Timer? _timer;

  static Future<void> init() async {
    try {
      await Firebase.initializeApp(options: _options);
      await GoogleSignIn.instance.initialize(serverClientId: _webClientId);
      ready = true;
    } catch (e) {
      lastError = 'Could not start Google backup: $e';
      debugPrint(lastError);
    }
  }

  static User? get user => ready ? FirebaseAuth.instance.currentUser : null;
  static String get email => user?.email ?? '';

  /// Returns null on success, or an error message.
  static Future<String?> signIn() async {
    if (!ready) return lastError ?? 'Google backup is not available';
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) return 'Google did not return a sign-in token';
      await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
      status.value++;
      return null;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return 'Sign-in cancelled';
      return 'Google sign-in failed: ${e.description ?? e.code.name}';
    } catch (e) {
      return 'Sign-in failed: $e';
    }
  }

  static Future<void> signOut() async {
    try {
      await FirebaseAuth.instance.signOut();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    lastBackup = null;
    status.value++;
  }

  // ---------- Encryption ----------
  static final AesGcm _aes = AesGcm.with256bits();

  static Future<SecretKey> _key(String uid) async {
    final h = await Sha256().hash(utf8.encode('renewals-backup-v1:$uid'));
    return SecretKey(h.bytes);
  }

  static Future<String> _encrypt(String text, String uid) async {
    final box = await _aes.encrypt(utf8.encode(text), secretKey: await _key(uid));
    return base64Encode(box.concatenation());
  }

  static Future<String> _decrypt(String data, String uid) async {
    final box = SecretBox.fromConcatenation(base64Decode(data), nonceLength: 12, macLength: 16);
    final clear = await _aes.decrypt(box, secretKey: await _key(uid));
    return utf8.decode(clear);
  }

  static DocumentReference<Map<String, dynamic>> _latest(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid).collection('backup').doc('latest');

  // ---------- Backup ----------
  /// Called after every change. Waits a little so many quick edits make one backup.
  static void scheduleBackup() {
    if (user == null) return;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 10), () {
      backupNow();
    });
  }

  /// Returns null on success, or an error message.
  static Future<String?> backupNow() async {
    final u = user;
    if (u == null) return 'Not signed in';
    if (busy) return null;
    busy = true;
    status.value++;
    try {
      final json = await DB.exportJson();
      final data = await _encrypt(json, u.uid);
      if (data.length > 950000) return 'Backup is too large for one save';
      final doc = <String, Object?>{
        'data': data,
        'updated': FieldValue.serverTimestamp(),
        'size': json.length,
        'v': 1,
      };
      await _latest(u.uid).set(doc);
      // One copy per day as well, in case something goes wrong.
      await FirebaseFirestore.instance
          .collection('users')
          .doc(u.uid)
          .collection('daily')
          .doc(toIso(today()))
          .set(doc);
      lastBackup = DateTime.now();
      lastError = null;
      return null;
    } catch (e) {
      lastError = 'Backup failed: $e';
      return lastError;
    } finally {
      busy = false;
      status.value++;
    }
  }

  /// When the cloud backup was saved, or null if there is none.
  static Future<DateTime?> cloudBackupTime() async {
    final u = user;
    if (u == null) return null;
    final snap = await _latest(u.uid).get();
    if (!snap.exists) return null;
    final t = snap.data()?['updated'];
    return t is Timestamp ? t.toDate() : DateTime.now();
  }

  /// Replaces all data on this phone with the cloud backup. Returns null on success.
  static Future<String?> restore() async {
    final u = user;
    if (u == null) return 'Not signed in';
    try {
      final snap = await _latest(u.uid).get();
      final data = snap.data()?['data'];
      if (data is! String) return 'No backup found for this Google account';
      final json = await _decrypt(data, u.uid);
      await DB.importJson(json);
      status.value++;
      return null;
    } catch (e) {
      return 'Restore failed: $e';
    }
  }
}
