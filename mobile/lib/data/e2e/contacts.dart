import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../../core/storage/local_cache.dart';

/// What this phone knows about other people's message keys, kept on the
/// phone (not the server, which is what it checks).
///
/// The first key seen for someone is trusted; if a later message or chat
/// shows a different one, their chats say their security code changed.
/// That's how a key swapped on the server would show up. Comparing the
/// security code in person settles it, and marks the key as verified.
abstract final class ContactKeys {
  static String _me = '';

  /// Whose phone this is; each signed-in person keeps their own record.
  static void signedIn(String personId) => _me = personId;

  static Map<String, String> _read(String name) {
    final raw = LocalCache.prefs.get('e2e_${name}_$_me');
    return raw == null
        ? {}
        : (jsonDecode(raw) as Map<String, dynamic>).cast<String, String>();
  }

  static void _write(String name, Map<String, String> value) =>
      LocalCache.prefs.put('e2e_${name}_$_me', jsonEncode(value));

  /// Records [publicKey] as [personId]'s. A key that differs from the one
  /// seen before is a change their chats will mention.
  static void note(String personId, String publicKey) {
    if (_me.isEmpty || personId == _me) return;
    final seen = _read('seen');
    final before = seen[personId];
    if (before == publicKey) return;
    seen[personId] = publicKey;
    _write('seen', seen);
    if (before != null) {
      _write('changed', {..._read('changed'), personId: publicKey});
    }
  }

  /// Their key changed since this phone first saw it, and the code hasn't
  /// been looked at since.
  static bool changed(String personId) =>
      _read('changed').containsKey(personId);

  /// The key last seen for them.
  static String? keyOf(String personId) => _read('seen')[personId];

  /// Whether they verified [publicKey] in person.
  static bool verified(String personId, String publicKey) =>
      _read('verified')[personId] == publicKey;

  /// Looked at the new code: the change notice goes.
  static void acknowledge(String personId) =>
      _write('changed', _read('changed')..remove(personId));

  static void markVerified(String personId, String publicKey) {
    _write('verified', {..._read('verified'), personId: publicKey});
    acknowledge(personId);
  }

  /// The security code for a chat between two people: 60 digits in twelve
  /// groups of five, the same on both phones, worked out from both
  /// people's ids and keys.
  static Future<List<String>> securityCode(
    String personA,
    String keyA,
    String personB,
    String keyB,
  ) async {
    final sides = ['$personA:$keyA', '$personB:$keyB']..sort();
    final hash = await Sha512().hash(utf8.encode(sides.join('|')));
    final bytes = hash.bytes;
    return [
      for (var i = 0; i < 12; i++)
        (((bytes[i * 5] << 32) |
                    (bytes[i * 5 + 1] << 24) |
                    (bytes[i * 5 + 2] << 16) |
                    (bytes[i * 5 + 3] << 8) |
                    bytes[i * 5 + 4]) %
                100000)
            .toString()
            .padLeft(5, '0'),
    ];
  }
}
