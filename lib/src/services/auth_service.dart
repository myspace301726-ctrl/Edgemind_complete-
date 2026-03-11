import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'logger.dart';

/// Local-only authentication service.
/// - Registration state: SharedPreferences
/// - PIN: SHA-256 hashed, stored in flutter_secure_storage (Android Keystore)
/// - Nothing ever leaves the device.
class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _keyPin       = 'em_pin_hash';
  static const _keyUsername  = 'em_username';
  static const _keyAttempts  = 'em_pin_attempts';
  static const _keyLockUntil = 'em_lock_until';
  static const _prefRegistered = 'em_registered';

  static const int _maxAttempts = 5;
  static const int _lockoutSeconds = 30;

  // ─────────────────────────────────────────────
  // Registration
  // ─────────────────────────────────────────────

  Future<bool> isRegistered() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefRegistered) ?? false;
  }

  Future<void> register(String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUsername, username);
    await prefs.setBool(_prefRegistered, true);
    LogService.info('[Auth] Registered user: $username');
  }

  Future<String?> getUsername() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyUsername);
  }

  // ─────────────────────────────────────────────
  // PIN management
  // ─────────────────────────────────────────────

  Future<bool> hasPin() async {
    final hash = await _storage.read(key: _keyPin);
    return hash != null && hash.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    final hash = _hashPin(pin);
    await _storage.write(key: _keyPin, value: hash);
    await _resetAttempts();
    LogService.info('[Auth] PIN set (hash stored)');
  }

  /// Returns true if PIN matches, false otherwise.
  /// Manages attempt counter and lockout.
  Future<({bool ok, bool locked, int remaining, int lockSeconds})>
      validatePin(String pin) async {
    // Check lockout
    final lockResult = await _checkLockout();
    if (lockResult.locked) {
      return (ok: false, locked: true,
              remaining: 0, lockSeconds: lockResult.seconds);
    }

    final stored = await _storage.read(key: _keyPin);
    if (stored == null) {
      return (ok: false, locked: false, remaining: _maxAttempts, lockSeconds: 0);
    }

    if (_hashPin(pin) == stored) {
      await _resetAttempts();
      return (ok: true, locked: false, remaining: _maxAttempts, lockSeconds: 0);
    }

    // Wrong – increment attempts
    final attempts = await _incrementAttempts();
    final remaining = _maxAttempts - attempts;

    if (remaining <= 0) {
      await _setLockout();
      return (ok: false, locked: true,
              remaining: 0, lockSeconds: _lockoutSeconds);
    }

    return (ok: false, locked: false, remaining: remaining, lockSeconds: 0);
  }

  /// Clears PIN and registration – used by Forgot PIN flow.
  Future<void> clearAll() async {
    await _storage.deleteAll();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefRegistered);
    await prefs.remove(_keyUsername);
    await prefs.remove(_keyAttempts);
    await prefs.remove(_keyLockUntil);
    LogService.info('[Auth] All auth data cleared');
  }

  /// Clears only the PIN – used by Change PIN flow.
  Future<void> clearPin() async {
    await _storage.delete(key: _keyPin);
    await _resetAttempts();
    LogService.info('[Auth] PIN cleared');
  }

  // ─────────────────────────────────────────────
  // Internal helpers
  // ─────────────────────────────────────────────

  String _hashPin(String pin) {
    final bytes = utf8.encode(pin);
    return sha256.convert(bytes).toString();
  }

  Future<int> _incrementAttempts() async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getInt(_keyAttempts) ?? 0;
    final next = current + 1;
    await prefs.setInt(_keyAttempts, next);
    return next;
  }

  Future<void> _resetAttempts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyAttempts);
    await prefs.remove(_keyLockUntil);
  }

  Future<void> _setLockout() async {
    final prefs = await SharedPreferences.getInstance();
    final until = DateTime.now()
        .add(const Duration(seconds: _lockoutSeconds))
        .millisecondsSinceEpoch;
    await prefs.setInt(_keyLockUntil, until);
  }

  Future<({bool locked, int seconds})> _checkLockout() async {
    final prefs = await SharedPreferences.getInstance();
    final until = prefs.getInt(_keyLockUntil);
    if (until == null) return (locked: false, seconds: 0);
    final remaining = until - DateTime.now().millisecondsSinceEpoch;
    if (remaining <= 0) {
      await _resetAttempts();
      return (locked: false, seconds: 0);
    }
    return (locked: true, seconds: (remaining / 1000).ceil());
  }
}
