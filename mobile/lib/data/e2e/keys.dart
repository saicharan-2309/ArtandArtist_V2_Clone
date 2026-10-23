import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'backup.dart';
import 'contacts.dart';
import 'envelope.dart';

/// The signed-in person's message key. The private half lives in the
/// phone's secure storage (Android Keystore) and never goes to the server
/// unlocked; the public half is published in `person_keys` so others can
/// lock messages to them.
abstract final class MessageKeys {
  static const _storage = FlutterSecureStorage();

  static String? _personId;
  static SimpleKeyPair? _pair;

  /// A key was made on this phone this session and has no backup yet:
  /// the app offers to back it up.
  static bool offerBackup = false;

  static String _slot(String personId) => 'e2e_private_$personId';

  static SupabaseClient get _db => Supabase.instance.client;

  /// Gets this phone ready to read [personId]'s messages: their key from
  /// secure storage, or a new one when they have nothing to restore.
  /// [KeyState.restore] when a backup exists and this phone doesn't have
  /// the key yet: the app asks for the backup password first, so a new
  /// key doesn't replace the one their messages are locked to.
  static Future<KeyState> prepare(String personId) async {
    if (_personId == personId && _pair != null) return KeyState.ready;
    final stored = await _storage.read(key: _slot(personId));
    if (stored != null) {
      await _use(personId, await Envelope.keyPairFrom(base64Decode(stored)));
      return KeyState.ready;
    }
    if (await hasBackup(personId)) return KeyState.restore;
    await _startWith(personId, await Envelope.newKeyPair());
    offerBackup = true;
    return KeyState.ready;
  }

  static Future<void> _use(String personId, SimpleKeyPair pair) async {
    _personId = personId;
    _pair = pair;
    ContactKeys.signedIn(personId);
    await _publish(personId, pair);
  }

  static Future<void> _startWith(String personId, SimpleKeyPair pair) async {
    await _storage.write(
      key: _slot(personId),
      value: base64Encode(await Envelope.privateKeyOf(pair)),
    );
    await _use(personId, pair);
  }

  static Future<bool> hasBackup(String personId) async =>
      (await _db
              .from('key_backups')
              .select('person_id')
              .eq('person_id', personId))
          .isNotEmpty;

  /// Opens the backup with [password]; false when it's the wrong one.
  static Future<bool> restore(String personId, String password) async {
    final rows = await _db
        .from('key_backups')
        .select('backup')
        .eq('person_id', personId);
    final backup = rows.firstOrNull?['backup'];
    if (backup is! Map) return false;
    final private = await KeyBackup.unlock(
      backup.cast<String, dynamic>(),
      password,
      personId,
    );
    if (private == null) return false;
    await _startWith(personId, await Envelope.keyPairFrom(private));
    return true;
  }

  /// Gives up on the backup: a new key, so earlier messages can't be read
  /// on this phone. The old backup goes; the app offers a new one.
  static Future<void> startFresh(String personId) async {
    await _db.from('key_backups').delete().eq('person_id', personId);
    await _startWith(personId, await Envelope.newKeyPair());
    offerBackup = true;
  }

  /// Backs up this phone's key, locked with [password] (replacing any
  /// earlier backup, so this also changes the password).
  static Future<void> backUp(String password) async {
    final pair = _pair, me = _personId;
    if (pair == null || me == null) throw StateError('No message key yet');
    await _db.from('key_backups').upsert({
      'person_id': me,
      'backup': await KeyBackup.lock(
        await Envelope.privateKeyOf(pair),
        password,
        me,
      ),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    offerBackup = false;
  }

  /// Turns the backup off: a new phone won't get earlier messages.
  static Future<void> removeBackup() async {
    final me = _personId;
    if (me == null) return;
    await _db.from('key_backups').delete().eq('person_id', me);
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
    final readers = {
      for (final r in rows.cast<Map<String, dynamic>>())
        r['person_id'] as String: r['public_key'] as String,
    };
    readers.forEach(ContactKeys.note);
    return Envelope.lock(text, pair, {
      ...readers,
      // Always readable by the sender, even before their key is listed.
      _personId!: await Envelope.publicKeyOf(pair),
    });
  }

  /// The text of a locked message, or null when this phone can't open it.
  /// [from] is who sent it: their key is noted, so a change shows.
  static Future<String?> open(Object? envelope, {String? from}) async {
    final pair = _pair, me = _personId;
    if (envelope is! Map || pair == null || me == null) return null;
    final text = await Envelope.unlock(
      envelope.cast<String, dynamic>(),
      me,
      pair,
    );
    if (text != null && from != null && envelope['from'] is String) {
      ContactKeys.note(from, envelope['from'] as String);
    }
    return text;
  }

  /// Who this phone's key belongs to.
  static String? get personId => _personId;

  static Future<String?> myPublicKey() async {
    final pair = _pair;
    return pair == null ? null : Envelope.publicKeyOf(pair);
  }

  /// [personId]'s published key, or null if they have none yet.
  static Future<String?> publicKeyFor(String personId) async =>
      (await _db
                  .from('person_keys')
                  .select('public_key')
                  .eq('person_id', personId))
              .firstOrNull?['public_key']
          as String?;

  /// Forgets the key in memory on sign-out; it stays in secure storage
  /// for when they sign in again on this phone.
  static void signOut() {
    _personId = null;
    _pair = null;
    offerBackup = false;
  }

  @visibleForTesting
  static void useForTest(String personId, SimpleKeyPair pair) {
    _personId = personId;
    _pair = pair;
  }
}

/// Whether this phone can read messages yet.
enum KeyState { ready, restore }
