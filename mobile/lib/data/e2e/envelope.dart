import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Locks and unlocks end-to-end encrypted messages.
///
/// A message is locked once with a fresh key (AES-256-GCM). That key is
/// then locked for each reader with a key only the sender and that reader
/// can work out: X25519 between the sender's private key and the reader's
/// public key, stretched with HKDF-SHA256 and the message's nonce. Each
/// reader's copy is bound to their id, so copies can't be swapped between
/// readers. The envelope the server stores:
///
///     {"v": 1, "from": <sender public key>, "n": <nonce>,
///      "c": <ciphertext + tag>, "k": {<person id>: <locked key>}}
///
/// The sender is a reader too, so they can read what they sent.
abstract final class Envelope {
  static final _x25519 = X25519();
  static final _aes = AesGcm.with256bits();
  static final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static const _info = 'artonym/e2e/v1';

  /// Shared secrets by the other side's public key; working one out is the
  /// slow part, and chats repeat the same people.
  static final _shared = <String, Future<SecretKey>>{};

  static Future<SimpleKeyPair> newKeyPair() => _x25519.newKeyPair();

  static Future<SimpleKeyPair> keyPairFrom(List<int> privateKey) =>
      _x25519.newKeyPairFromSeed(privateKey);

  static Future<List<int>> privateKeyOf(SimpleKeyPair pair) =>
      pair.extractPrivateKeyBytes();

  static Future<String> publicKeyOf(SimpleKeyPair pair) async =>
      base64Encode((await pair.extractPublicKey()).bytes);

  static Future<SecretKey> _wrapKey(
    SimpleKeyPair mine,
    String myPublic,
    String theirPublic,
    List<int> nonce,
  ) async {
    final shared = await (_shared['$myPublic|$theirPublic'] ??= _x25519
        .sharedSecretKey(
          keyPair: mine,
          remotePublicKey: SimplePublicKey(
            base64Decode(theirPublic),
            type: KeyPairType.x25519,
          ),
        ));
    return _hkdf.deriveKey(
      secretKey: shared,
      nonce: nonce,
      info: utf8.encode(_info),
    );
  }

  /// Locks [text] for [readers] (person id → public key).
  static Future<Map<String, Object>> lock(
    String text,
    SimpleKeyPair mine,
    Map<String, String> readers,
  ) async {
    final myPublic = await publicKeyOf(mine);
    final messageKey = await _aes.newSecretKey();
    final box = await _aes.encrypt(utf8.encode(text), secretKey: messageKey);
    final keyBytes = await messageKey.extractBytes();
    return {
      'v': 1,
      'from': myPublic,
      'n': base64Encode(box.nonce),
      'c': base64Encode([...box.cipherText, ...box.mac.bytes]),
      'k': {
        for (final MapEntry(key: id, value: theirs) in readers.entries)
          id: base64Encode(
            (await _aes.encrypt(
              keyBytes,
              secretKey: await _wrapKey(mine, myPublic, theirs, box.nonce),
              aad: utf8.encode(id),
            )).concatenation(),
          ),
      },
    };
  }

  /// The text of [envelope] for [me], or null when it wasn't locked for
  /// them, was locked for a key they no longer have, or was tampered with.
  static Future<String?> unlock(
    Map<String, dynamic> envelope,
    String me,
    SimpleKeyPair mine,
  ) async {
    try {
      if (envelope['v'] != 1) return null;
      final mineLocked = (envelope['k'] as Map?)?[me];
      if (mineLocked is! String) return null;
      final nonce = base64Decode(envelope['n'] as String);
      final wrapKey = await _wrapKey(
        mine,
        await publicKeyOf(mine),
        envelope['from'] as String,
        nonce,
      );
      final keyBytes = await _aes.decrypt(
        SecretBox.fromConcatenation(
          base64Decode(mineLocked),
          nonceLength: _aes.nonceLength,
          macLength: _aes.macAlgorithm.macLength,
        ),
        secretKey: wrapKey,
        aad: utf8.encode(me),
      );
      final sealed = base64Decode(envelope['c'] as String);
      final tag = _aes.macAlgorithm.macLength;
      return utf8.decode(
        await _aes.decrypt(
          SecretBox(
            sealed.sublist(0, sealed.length - tag),
            nonce: nonce,
            mac: Mac(sealed.sublist(sealed.length - tag)),
          ),
          secretKey: SecretKey(keyBytes),
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
