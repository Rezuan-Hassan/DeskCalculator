import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Encrypted local storage wrapper for the user's Gemini API key.
/// Never logs keys and never exposes stored values back to settings UI.
class ApiKeyService {
  const ApiKeyService();

  static const String _storageKey = 'gemini_api_key_encrypted_v1';

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  /// Returns whether a non-empty key is currently stored without exposing it.
  Future<bool> hasSavedKey() async {
    final value = await _secureStorage.read(key: _storageKey);
    return value != null && value.trim().isNotEmpty;
  }

  /// Encrypts and saves the given API key locally.
  Future<void> saveKey(String rawKey) async {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('API key cannot be empty.');
    }
    await _secureStorage.write(key: _storageKey, value: trimmed);
  }

  /// Permanently removes the stored API key.
  Future<void> deleteKey() async {
    await _secureStorage.delete(key: _storageKey);
  }

  /// Internal accessor intended solely for outbound Gemini HTTPS requests.
  /// Do NOT load this value into controllers, widgets, logs, or error strings.
  Future<String?> readKeyForRequest() async {
    final value = await _secureStorage.read(key: _storageKey);
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}
