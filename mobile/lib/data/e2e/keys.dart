import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'envelope.dart';

/// Opens messages sent before messages were stored on the server, which
/// were locked on the phone with the person's message key.
///
/// The keys a phone has (in secure storage) and the ones kept with the
/// account (`key_vault`, readable only by them) are pooled, so each phone
/// opens every old message any of their phones could. Nothing is ever
/// asked for: a key that isn't anywhere just leaves those messages shut.
/// New messages need no key at all.
abstract final class MessageKeys {
  static const _storage = FlutterSecureStorage();

  static String? _personId;
  static List<SimpleKeyPair> _keys = const [];

  /// Keys kept, at most.
  static const _keep = 20;

  static String _slot(String personId) => 'e2e_private_$personId';
  static String _oldSlot(String personId) => 'e2e_old_$personId';

  static SupabaseClient get _db => Supabase.instance.client;

  /// Gathers [personId]'s keys from this phone and their account, and
  /// keeps the whole set in both. Never fails sign-in: without keys, old
  /// messages just don't open.
  static Future<void> prepare(String personId) async {
    if (_personId == personId) return;
    try {
      final here = [
        if (await _storage.read(key: _slot(personId)) case final k?)
          await Envelope.keyPairFrom(base64Decode(k)),
        if (await _storage.read(key: _oldSlot(personId)) case final raw?)
          for (final k in (jsonDecode(raw) as List).cast<String>())
            await Envelope.keyPairFrom(base64Decode(k)),
      ];
      final rows = await _db
          .from('key_vault')
          .select('keys')
          .eq('person_id', personId);
      final kept = rows.firstOrNull?['keys'];
      final vault = [
        if (kept is List)
          for (final k in kept.cast<String>())
            await Envelope.keyPairFrom(base64Decode(k)),
      ];
      final all = await _distinct([...vault, ...here]);
      _personId = personId;
      _keys = all;
      // Something this phone had that the account didn't: share it.
      if (all.length == vault.length) return;
      final encoded = [
        for (final k in all) base64Encode(await Envelope.privateKeyOf(k)),
      ];
      await _storage.write(key: _oldSlot(personId), value: jsonEncode(encoded));
      await _db.from('key_vault').upsert({
        'person_id': personId,
        'keys': encoded,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      _personId = personId;
      debugPrint('Message keys unavailable: $e');
    }
  }

  static Future<List<SimpleKeyPair>> _distinct(List<SimpleKeyPair> keys) async {
    final seen = <String>{};
    return [
      for (final k in keys)
        if (seen.add(await Envelope.publicKeyOf(k))) k,
    ].take(_keep).toList();
  }

  /// The text of a message locked before, or null when none of their keys
  /// opens it.
  static Future<String?> open(Object? envelope) async {
    final me = _personId;
    if (envelope is! Map || me == null) return null;
    final locked = envelope.cast<String, dynamic>();
    for (final k in _keys) {
      final text = await Envelope.unlock(locked, me, k);
      if (text != null) return text;
    }
    return null;
  }

  /// Forgets the keys in memory on sign-out; they stay in secure storage.
  static void signOut() {
    _personId = null;
    _keys = const [];
  }

  @visibleForTesting
  static void useForTest(String personId, List<SimpleKeyPair> keys) {
    _personId = personId;
    _keys = keys;
  }
}
