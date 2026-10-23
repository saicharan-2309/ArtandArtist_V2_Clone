import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'envelope.dart';

/// The signed-in person's message key. The private half lives in the
/// phone's secure storage (Android Keystore) and never goes to the server
/// unlocked; the public half is published in `person_keys` so others can
/// lock messages to them.
abstract final class MessageKeys {
  static const _storage = FlutterSecureStorage();

  static String? _personId;
  static SimpleKeyPair? _pair;

  static String _slot(String personId) => 'e2e_private_$personId';

  /// Loads this phone's key for [personId], or makes and publishes one.
  static Future<void> ensure(String personId) async {
    if (_personId == personId && _pair != null) return;
    final stored = await _storage.read(key: _slot(personId));
    final pair = stored == null
        ? await Envelope.newKeyPair()
        : await Envelope.keyPairFrom(base64Decode(stored));
    if (stored == null) {
      await _storage.write(
        key: _slot(personId),
        value: base64Encode(await Envelope.privateKeyOf(pair)),
      );
    }
    _personId = personId;
    _pair = pair;
    await _publish(personId, pair);
  }

  /// Makes sure the published key is this phone's: a new phone, or one
  /// that started over, replaces it.
  static Future<void> _publish(String personId, SimpleKeyPair pair) async {
    final mine = await Envelope.publicKeyOf(pair);
    final db = Supabase.instance.client;
    final rows = await db
        .from('person_keys')
        .select('public_key')
        .eq('person_id', personId);
    if (rows.firstOrNull?['public_key'] == mine) return;
    await db.from('person_keys').upsert({
      'person_id': personId,
      'public_key': mine,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Locks [text] for everyone who may read the chat.
  static Future<Map<String, Object>> lockFor(
    String conversationId,
    String text,
  ) async {
    final pair = _pair;
    if (pair == null) throw StateError('No message key yet');
    final rows = await Supabase.instance.client.rpc<List<dynamic>>(
      'conversation_keys',
      params: {'conversation': conversationId},
    );
    return Envelope.lock(text, pair, {
      for (final r in rows.cast<Map<String, dynamic>>())
        r['person_id'] as String: r['public_key'] as String,
      // Always readable by the sender, even before their key is listed.
      _personId!: await Envelope.publicKeyOf(pair),
    });
  }

  /// The text of a locked message, or null when this phone can't open it.
  static Future<String?> open(Object? envelope) async {
    final pair = _pair, me = _personId;
    if (envelope is! Map || pair == null || me == null) return null;
    return Envelope.unlock(envelope.cast<String, dynamic>(), me, pair);
  }

  /// Forgets the key in memory on sign-out; it stays in secure storage
  /// for when they sign in again on this phone.
  static void signOut() {
    _personId = null;
    _pair = null;
  }

  @visibleForTesting
  static void useForTest(String personId, SimpleKeyPair pair) {
    _personId = personId;
    _pair = pair;
  }
}
