import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'backup.dart';
import 'contacts.dart';
import 'envelope.dart';

/// The signed-in person's message key. The private half lives in the
/// phone's secure storage (Android Keystore) and in their account
/// (`key_vault`, readable only by them signed in); the public half is
/// published in `person_keys` so others can lock messages to them.
///
/// A person has one key on all their phones: a new phone fetches it from
/// their account after sign-in, so every phone reads every message, old
/// and new, with nothing to approve. A phone whose account has no copy yet
/// (their other phone runs an older version) asks that phone instead
/// ([requestLink], approved with [approveLink]) or uses the backup. Keys
/// that were replaced are kept ([_old]) so older messages still open.
abstract final class MessageKeys {
  static const _storage = FlutterSecureStorage();

  static String? _personId;
  static SimpleKeyPair? _pair;
  static List<SimpleKeyPair> _old = const [];

  /// [_pair] is the person's current key (not one replaced elsewhere).
  static bool _current = false;

  /// Replaced keys kept on a phone, at most.
  static const _keepOld = 20;

  static String _slot(String personId) => 'e2e_private_$personId';
  static String _oldSlot(String personId) => 'e2e_old_$personId';

  static SupabaseClient get _db => Supabase.instance.client;

  /// Gets this phone ready to read [personId]'s messages. [KeyState.link]
  /// when their key is on another phone (or in the backup) and not here
  /// yet: the app asks for it rather than making a new one, which would
  /// leave their other phones unable to read.
  static Future<KeyState> prepare(String personId) async {
    if (_personId == personId && _current) return KeyState.ready;
    final stored = await _storage.read(key: _slot(personId));
    final old = await _readOld(personId);
    final published = await publicKeyFor(personId);
    final vault = await _fromVault(personId);
    final vaultKey = vault == null
        ? null
        : await Envelope.publicKeyOf(vault[0]);
    if (stored != null) {
      final pair = await Envelope.keyPairFrom(base64Decode(stored));
      final mine = await Envelope.publicKeyOf(pair);
      if (published == null || published == mine) {
        if (vaultKey == mine && await _covers(old, vault!.skip(1))) {
          await _use(personId, pair, old);
        } else {
          // The account has no copy yet, an older one, or keys another
          // phone brought: both end up with all of them.
          await _save(personId, pair, [...old, ...?vault]);
        }
        if (published == null) await _publish(personId, pair);
        return KeyState.ready;
      }
      // Replaced on another phone, which left the new key in the account.
      if (vault != null && vaultKey == published) {
        await _save(personId, vault[0], [...vault.skip(1), pair, ...old]);
        return KeyState.ready;
      }
      // Replaced on another phone. Still read what this key can open.
      for (final o in old) {
        if (await Envelope.publicKeyOf(o) == published) {
          await _save(personId, o, [pair, ...old.where((x) => x != o)]);
          return KeyState.ready;
        }
      }
      await _use(personId, pair, old, current: false);
      return KeyState.link;
    }
    // A phone new to them: their keys come from their account.
    if (vault != null && (published == null || vaultKey == published)) {
      await _save(personId, vault[0], vault.skip(1).toList());
      if (published == null) await _publish(personId, vault[0]);
      return KeyState.ready;
    }
    if (published != null || await hasBackup(personId)) return KeyState.link;
    await _startWith(personId, await Envelope.newKeyPair());
    return KeyState.ready;
  }

  /// Whether [have] already holds every key in [wanted].
  static Future<bool> _covers(
    Iterable<SimpleKeyPair> have,
    Iterable<SimpleKeyPair> wanted,
  ) async {
    final held = {for (final k in have) await Envelope.publicKeyOf(k)};
    for (final k in wanted) {
      if (!held.contains(await Envelope.publicKeyOf(k))) return false;
    }
    return true;
  }

  /// The keys kept with their account, current first; null when none.
  static Future<List<SimpleKeyPair>?> _fromVault(String personId) async {
    final List<Map<String, dynamic>> rows;
    try {
      rows = await _db
          .from('key_vault')
          .select('keys')
          .eq('person_id', personId);
    } on PostgrestException catch (e) {
      // Not there to ask: carry on as if it were empty.
      debugPrint('Message keys in the account unavailable: ${e.message}');
      return null;
    }
    final keys = rows.firstOrNull?['keys'];
    if (keys is! List || keys.isEmpty) return null;
    return [
      for (final k in keys.cast<String>())
        await Envelope.keyPairFrom(base64Decode(k)),
    ];
  }

  static Future<List<SimpleKeyPair>> _readOld(String personId) async {
    final raw = await _storage.read(key: _oldSlot(personId));
    if (raw == null) return const [];
    return [
      for (final k in (jsonDecode(raw) as List).cast<String>())
        await Envelope.keyPairFrom(base64Decode(k)),
    ];
  }

  static Future<void> _use(
    String personId,
    SimpleKeyPair pair,
    List<SimpleKeyPair> old, {
    bool current = true,
  }) async {
    _personId = personId;
    _pair = pair;
    _old = old;
    _current = current;
    ContactKeys.signedIn(personId);
  }

  /// Keeps [pair] as the key on this phone, with [old] (duplicates and
  /// anything past [_keepOld] dropped).
  static Future<void> _save(
    String personId,
    SimpleKeyPair pair,
    List<SimpleKeyPair> old,
  ) async {
    final current = await Envelope.publicKeyOf(pair);
    final seen = {current};
    final kept = <SimpleKeyPair>[];
    for (final o in old) {
      if (seen.add(await Envelope.publicKeyOf(o))) kept.add(o);
    }
    final keep = kept.take(_keepOld).toList();
    await _storage.write(
      key: _slot(personId),
      value: base64Encode(await Envelope.privateKeyOf(pair)),
    );
    await _storage.write(
      key: _oldSlot(personId),
      value: jsonEncode([
        for (final o in keep) base64Encode(await Envelope.privateKeyOf(o)),
      ]),
    );
    await _use(personId, pair, keep);
    // With their account too, so their other phones open messages.
    try {
      await _db.from('key_vault').upsert({
        'person_id': personId,
        'keys': [
          for (final k in [pair, ...keep])
            base64Encode(await Envelope.privateKeyOf(k)),
        ],
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      // The next start tries again.
      debugPrint('Keeping message keys with the account failed: $e');
    }
  }

  /// A key of this phone's own, published over any other: the person's
  /// other phones then get it from this one.
  static Future<void> _startWith(String personId, SimpleKeyPair pair) async {
    final here = _personId == personId;
    await _save(personId, pair, [
      if (here) ...[?_pair, ..._old],
    ]);
    await _publish(personId, pair);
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
    // The current key, then the ones it replaced (32 bytes each).
    final keys = [
      for (var i = 0; i + 32 <= private.length; i += 32)
        await Envelope.keyPairFrom(private.sublist(i, i + 32)),
    ];
    final here = _personId == personId
        ? [?_pair, ..._old]
        : const <SimpleKeyPair>[];
    final mine = await Envelope.publicKeyOf(keys.first);
    await _save(personId, keys.first, [...keys.skip(1), ...here]);
    if (await publicKeyFor(personId) != mine) {
      await _publish(personId, keys.first);
    }
    return true;
  }

  /// Gives up on the backup and other phones: a new key, so earlier
  /// messages this phone never had can't be read here. The old backup
  /// goes; the app offers a new one.
  static Future<void> startFresh(String personId) async {
    await _db.from('key_backups').delete().eq('person_id', personId);
    await _startWith(personId, await Envelope.newKeyPair());
  }

  /// Backs up this phone's keys, locked with [password] (replacing any
  /// earlier backup, so this also changes the password).
  static Future<void> backUp(String password) async {
    final pair = _pair, me = _personId;
    if (pair == null || me == null) throw StateError('No message key yet');
    await _db.from('key_backups').upsert({
      'person_id': me,
      'backup': await KeyBackup.lock(
        [
          for (final k in [pair, ..._old.take(_keepOld)])
            ...await Envelope.privateKeyOf(k),
        ],
        password,
        me,
      ),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Turns the backup off: a new phone won't get earlier messages.
  static Future<void> removeBackup() async {
    final me = _personId;
    if (me == null) return;
    await _db.from('key_backups').delete().eq('person_id', me);
  }

  static Future<void> _publish(String personId, SimpleKeyPair pair) async {
    await _db.from('person_keys').upsert({
      'person_id': personId,
      'public_key': await Envelope.publicKeyOf(pair),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  // Another phone ---------------------------------------------------------

  /// The one-off key this phone is waiting with, by request id.
  static final _linking = <String, SimpleKeyPair>{};

  /// Asks the person's other phones for their key. Returns the request,
  /// whose [KeyLink.code] both phones show.
  static Future<KeyLink> requestLink(String personId) async {
    final pair = await Envelope.newKeyPair();
    final deviceKey = await Envelope.publicKeyOf(pair);
    // Anything this phone asked before and left behind.
    await _db
        .from('key_links')
        .delete()
        .eq('person_id', personId)
        .lt(
          'created_at',
          DateTime.now()
              .toUtc()
              .subtract(const Duration(minutes: 15))
              .toIso8601String(),
        );
    final row = await _db
        .from('key_links')
        .insert({
          'person_id': personId,
          'device_key': deviceKey,
          'device_name': Platform.isIOS ? 'iPhone' : 'Android phone',
        })
        .select('id')
        .single();
    final link = KeyLink(
      id: row['id'] as String,
      deviceKey: deviceKey,
      deviceName: Platform.isIOS ? 'iPhone' : 'Android phone',
    );
    _linking[link.id] = pair;
    return link;
  }

  /// Whether [link] was answered: [LinkAnswer.approved] once this phone
  /// has the key (and can read), [LinkAnswer.declined], or
  /// [LinkAnswer.waiting].
  static Future<LinkAnswer> checkLink(String personId, KeyLink link) async {
    final pair = _linking[link.id];
    if (pair == null) return LinkAnswer.declined;
    // Their other phone updated and left the key in their account.
    final vault = await _fromVault(personId);
    if (vault != null &&
        await Envelope.publicKeyOf(vault[0]) == await publicKeyFor(personId)) {
      final here = _personId == personId
          ? [?_pair, ..._old]
          : const <SimpleKeyPair>[];
      await _save(personId, vault[0], [...vault.skip(1), ...here]);
      _linking.remove(link.id);
      await _db.from('key_links').delete().eq('id', link.id);
      return LinkAnswer.approved;
    }
    final row = await _db
        .from('key_links')
        .select('sealed, declined')
        .eq('id', link.id)
        .maybeSingle();
    if (row == null || row['declined'] == true) return LinkAnswer.declined;
    final sealed = row['sealed'];
    if (sealed is! Map) return LinkAnswer.waiting;
    final opened = await Envelope.unlock(
      sealed.cast<String, dynamic>(),
      personId,
      pair,
    );
    final keys = opened == null
        ? null
        : (jsonDecode(opened) as Map<String, dynamic>)['keys'] as List?;
    if (keys == null || keys.isEmpty) return LinkAnswer.declined;
    final pairs = [
      for (final k in keys.cast<String>())
        await Envelope.keyPairFrom(base64Decode(k)),
    ];
    // Locked by the key itself: it came from a phone that has it.
    if (await Envelope.publicKeyOf(pairs.first) != sealed['from']) {
      return LinkAnswer.declined;
    }
    final here = _personId == personId
        ? [?_pair, ..._old]
        : const <SimpleKeyPair>[];
    await _save(personId, pairs.first, [...pairs.skip(1), ...here]);
    _linking.remove(link.id);
    await _db.from('key_links').delete().eq('id', link.id);
    return LinkAnswer.approved;
  }

  /// Requests from the person's other phones still waiting for an answer.
  /// Only a phone with their current key can answer.
  static Future<List<KeyLink>> pendingLinks() async {
    final pair = _pair, me = _personId;
    if (pair == null || me == null) return const [];
    if (await publicKeyFor(me) != await Envelope.publicKeyOf(pair)) {
      return const [];
    }
    final rows = await _db
        .from('key_links')
        .select('id, device_key, device_name')
        .eq('person_id', me)
        .isFilter('sealed', null)
        .eq('declined', false)
        .gt(
          'created_at',
          DateTime.now()
              .toUtc()
              .subtract(const Duration(minutes: 15))
              .toIso8601String(),
        )
        .order('created_at');
    return [
      for (final r in rows)
        if (!_linking.containsKey(r['id']))
          KeyLink(
            id: r['id'] as String,
            deviceKey: r['device_key'] as String,
            deviceName: r['device_name'] as String? ?? '',
          ),
    ];
  }

  /// Lets [link]'s phone read: this phone's keys, locked to its one-off key.
  static Future<void> approveLink(KeyLink link) async {
    final pair = _pair, me = _personId;
    if (pair == null || me == null) throw StateError('No message key yet');
    final keys = jsonEncode({
      'keys': [
        for (final k in [pair, ..._old])
          base64Encode(await Envelope.privateKeyOf(k)),
      ],
    });
    await _db
        .from('key_links')
        .update({
          'sealed': await Envelope.lock(keys, pair, {me: link.deviceKey}),
          'answered_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', link.id);
  }

  static Future<void> declineLink(KeyLink link) => _db
      .from('key_links')
      .update({
        'declined': true,
        'answered_at': DateTime.now().toUtc().toIso8601String(),
      })
      .eq('id', link.id);

  // Messages --------------------------------------------------------------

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
    final locked = envelope.cast<String, dynamic>();
    String? text;
    for (final k in [pair, ..._old]) {
      text = await Envelope.unlock(locked, me, k);
      if (text != null) break;
    }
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
    _old = const [];
    _current = false;
    _linking.clear();
  }

  @visibleForTesting
  static void useForTest(
    String personId,
    SimpleKeyPair pair, [
    List<SimpleKeyPair> old = const [],
  ]) {
    _personId = personId;
    _pair = pair;
    _old = old;
    _current = true;
  }
}

/// Whether this phone can read messages yet: [link] when the key has to
/// come from another phone or the backup.
enum KeyState { ready, link }

enum LinkAnswer { waiting, approved, declined }

/// A phone asking for the person's message key.
class KeyLink {
  const KeyLink({
    required this.id,
    required this.deviceKey,
    required this.deviceName,
  });

  final String id;
  final String deviceKey;
  final String deviceName;

  /// Six digits from the asking phone's one-off key, shown on both phones
  /// so the person can see the request is the phone in their hand.
  Future<String> code() async {
    final hash = await Sha256().hash(utf8.encode(deviceKey));
    final b = hash.bytes;
    final n = ((b[0] << 16) | (b[1] << 8) | b[2]) % 1000000;
    final s = n.toString().padLeft(6, '0');
    return '${s.substring(0, 3)} ${s.substring(3)}';
  }
}
