import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fingerprint, face or device PIN unlock for a signed-in customer, so a
/// 30-day mobile sign-in does not need a new WhatsApp code on every visit.
/// The choice is kept per device.
class AppLock {
  AppLock._();
  static final _auth = LocalAuthentication();
  static const _key = 'appLock.v1';

  /// Locks again when the app returns after this long in the background.
  static const relockAfter = Duration(minutes: 5);

  static Future<bool> available() async {
    if (kIsWeb) return false;
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> enabled() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  static Future<void> setEnabled(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_key, value);

  /// Shows the system prompt. Returns false if cancelled or unavailable.
  static Future<bool> unlock() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock AVM bazaar',
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
