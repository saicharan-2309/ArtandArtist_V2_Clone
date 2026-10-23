import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Locks a message key with the person's backup password, so a new phone
/// can restore it. The password never leaves the phone: it's stretched
/// with Argon2id (slow and memory-hungry on purpose, so guessing is
/// expensive even for someone holding the backup), and the result locks
/// the key with AES-256-GCM, bound to the person's id. The settings travel
/// with the backup so they can be raised later.
///
/// What the server stores:
///
///     {"v": 1, "kdf": "argon2id", "m": <KiB>, "t": <passes>, "p": 1,
///      "salt": ..., "n": <nonce>, "c": <locked key + tag>}
abstract final class KeyBackup {
  static final _aes = AesGcm.with256bits();

  /// OWASP's recommended minimum for Argon2id: 19 MiB, two passes.
  static const _memory = 19456, _passes = 2;

  /// Shortest password accepted. There's no server-side guard against
  /// guessing, so length is what protects the backup.
  static const minLength = 8;

  static Future<SecretKey> _stretch(
    String password,
    List<int> salt, {
    required int memory,
    required int passes,
  }) => Argon2id(
    parallelism: 1,
    memory: memory,
    iterations: passes,
    hashLength: 32,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

  static Future<Map<String, Object>> lock(
    List<int> privateKey,
    String password,
    String personId,
  ) async {
    final salt = SecretKeyData.random(length: 16).bytes;
    final box = await _aes.encrypt(
      privateKey,
      secretKey: await _stretch(
        password,
        salt,
        memory: _memory,
        passes: _passes,
      ),
      aad: utf8.encode(personId),
    );
    return {
      'v': 1,
      'kdf': 'argon2id',
      'm': _memory,
      't': _passes,
      'p': 1,
      'salt': base64Encode(salt),
      'n': base64Encode(box.nonce),
      'c': base64Encode([...box.cipherText, ...box.mac.bytes]),
    };
  }

  /// The private key, or null when the password is wrong.
  static Future<List<int>?> unlock(
    Map<String, dynamic> backup,
    String password,
    String personId,
  ) async {
    try {
      final sealed = base64Decode(backup['c'] as String);
      final tag = _aes.macAlgorithm.macLength;
      return await _aes.decrypt(
        SecretBox(
          sealed.sublist(0, sealed.length - tag),
          nonce: base64Decode(backup['n'] as String),
          mac: Mac(sealed.sublist(sealed.length - tag)),
        ),
        secretKey: await _stretch(
          password,
          base64Decode(backup['salt'] as String),
          memory: backup['m'] as int,
          passes: backup['t'] as int,
        ),
        aad: utf8.encode(personId),
      );
    } on SecretBoxAuthenticationError {
      return null;
    }
  }
}
