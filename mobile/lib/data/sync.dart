import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Alignment;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/session.dart';
import '../core/widgets/app_photo.dart';
import '../features/profile/profile_data.dart' show Availability;
import '../features/profile/profile_fields.dart';
import 'catalog.dart';
import 'models.dart';
import 'personal.dart';

/// Saves what the person does to the database when they're signed in.
///
/// Screens change straight away, as before; the write follows. If it
/// fails, they're told, and what's on screen stays until the next load.
/// In sample mode nothing is written.
class DbSync {
  DbSync(this._ref);

  final Ref _ref;

  SupabaseClient get _db => Supabase.instance.client;

  String? get _me => _ref.read(personalProvider)?.personId;

  void _run(
    String what,
    Future<void> Function(SupabaseClient db, String me) f,
  ) {
    final me = _me;
    if (me == null) return;
    f(_db, me).catchError((Object e) {
      debugPrint('Save failed ($what): $e');
      AppSession.say(
        "Couldn't save that. Check your connection and try again.",
      );
    });
  }

  bool _isHouse(String id) => _ref.read(catalogProvider).isOrg(id);

  // Follows, saves, blocks ------------------------------------------------------

  void follow(String id, bool on) => _run('follow', (db, me) async {
    final col = _isHouse(id) ? 'house_id' : 'person_id';
    if (on) {
      await db.from('follows').insert({'follower_id': me, col: id});
    } else {
      await db.from('follows').delete().eq('follower_id', me).eq(col, id);
    }
  });

  /// What kind of thing a saved id is.
  String? _itemType(String id) {
    final c = _ref.read(catalogProvider);
    if (c.isOrg(id)) return 'house';
    if (c.canSee(id)) return 'person';
    if (c.projects.any((p) => p.id == id)) return 'project';
    if (c.opportunities.any((o) => o.id == id)) return 'role';
    if (c.events.any((e) => e.id == id)) return 'event';
    if (c.posts.any((p) => p.id == id)) return 'post';
    return null;
  }

  void save(String id, bool on) => _run('save', (db, me) async {
    final type = _itemType(id);
    if (type == null) return;
    if (on) {
      await db.from('saved_items').upsert({
        'person_id': me,
        'item_type': type,
        'item_id': id,
      }, ignoreDuplicates: true);
    } else {
      await db
          .from('saved_items')
          .delete()
          .eq('person_id', me)
          .eq('item_id', id);
    }
  });

  void block(String id, bool on) => _run('block', (db, me) async {
    if (_isHouse(id)) return; // Houses can be muted, not blocked.
    if (on) {
      await db.from('blocks').upsert({
        'blocker_id': me,
        'blocked_id': id,
      }, ignoreDuplicates: true);
    } else {
      await db
          .from('blocks')
          .delete()
          .eq('blocker_id', me)
          .eq('blocked_id', id);
    }
  });

  // Interest -----------------------------------------------------------------------

  void sendInterest(String roleId, String note) =>
      _run('interest', (db, me) async {
        await db.from('interests').upsert({
          'role_id': roleId,
          'person_id': me,
          'note': note.isEmpty ? null : note,
          'withdrawn': false,
        }, onConflict: 'role_id,person_id');
      });

  void withdrawInterest(String roleId) => _run('withdraw', (db, me) async {
    await db
        .from('interests')
        .update({'withdrawn': true})
        .eq('role_id', roleId)
        .eq('person_id', me);
  });

  /// "Messaged" / "Not now" on interest someone sent.
  void reviewInterest(String id, String? status) =>
      _run('review', (db, me) async {
        await db
            .from('interests')
            .update({
              'review': switch (status) {
                'messaged' => 'messaged',
                'notNow' => 'not_now',
                _ => null,
              },
            })
            .eq('id', id);
      });

  // Conversations ------------------------------------------------------------------

  /// Threads started on this device, until the database gives their id.
  final _started = <String, Future<String>>{};

  Future<String> _real(String id) => _started[id] ?? Future.value(id);

  /// Starts (or finds) the thread in the database for a thread the screen
  /// already shows as [localId].
  void startConversation(String localId, String withId, Conversation c) {
    final me = _me;
    if (me == null) return;
    final house = _isHouse(withId);
    _started[localId] = _db
        .rpc<String>(
          'start_conversation',
          params: {
            'with_person': house ? null : withId,
            'with_house': house ? withId : null,
            'as_house': c.asId,
            'kind': c.context.kind.name,
            'label': c.context.label,
            'detail': c.context.detail,
            'ref_id': c.context.refId,
            'media_path': mediaPath(c.media),
          },
        )
        .catchError((Object e) {
          debugPrint('Save failed (start conversation): $e');
          AppSession.say(
            e is PostgrestException && e.message.contains('only takes messages')
                ? 'This person only takes messages from some people.'
                : "Couldn't start the conversation. Try again.",
          );
          throw e;
        });
  }

  void sendMessage(String conversationId, String? asHouse, String text) =>
      _run('message', (db, me) async {
        await db.from('messages').insert({
          'conversation_id': await _real(conversationId),
          'sender_id': me,
          'as_house_id': asHouse,
          'body': text,
        });
      });

  Future<void> _mySide(
    String conversationId,
    String? asHouse,
    Map<String, Object?> values,
  ) async {
    final me = _me!;
    final q = _db
        .from('conversation_parties')
        .update(values)
        .eq('conversation_id', await _real(conversationId));
    await (asHouse == null ? q.eq('person_id', me) : q.eq('house_id', asHouse));
  }

  void markConversationRead(String conversationId, String? asHouse) =>
      _run('read', (db, me) async {
        await _mySide(conversationId, asHouse, {
          'last_read_at': DateTime.now().toUtc().toIso8601String(),
        });
      });

  void muteConversation(String conversationId, String? asHouse, bool on) =>
      _run('mute', (db, me) async {
        await _mySide(conversationId, asHouse, {'muted': on});
      });

  // Notifications --------------------------------------------------------------------

  void readNotifications([String? id]) => _run('notifications', (db, me) async {
    final now = {'read_at': DateTime.now().toUtc().toIso8601String()};
    if (id != null) {
      await db.from('notifications').update(now).eq('id', id);
    } else {
      await db.from('notifications').update(now).isFilter('read_at', null);
    }
  });

  // Profile -----------------------------------------------------------------------------

  void saveProfile(Person p, String bio) => _run('profile', (db, me) async {
    await db
        .from('people')
        .update({
          'name': p.name,
          'headline': p.role,
          'city': p.city,
          'languages': p.languages,
          'bio': bio,
        })
        .eq('id', me);
  });

  void saveAvailability(Availability a) => _run('availability', (db, me) async {
    final from = a.from;
    await db
        .from('people')
        .update({
          'open_to_work': a.open,
          'available_from': from == null ? null : _date(from),
          'work_where': a.where,
        })
        .eq('id', me);
  });

  void saveProfileEdit(ProfileEdit e) =>
      _run('profile details', (db, me) async {
        await db.from('people').update(profileEditColumns(e)).eq('id', me);
      });

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// The storage path for an image: bundled sample images keep their
  /// 'sample/...' path, as the seed writes them.
  static String? mediaPath(Media? m) {
    if (m == null || m.file != null || m.path.isEmpty) return null;
    return Media.asset(m.path).replaceFirst('assets/images/', 'sample/');
  }
}

final dbSyncProvider = Provider<DbSync>((ref) => DbSync(ref));

/// The people columns the profile editor owns.
Map<String, Object?> profileEditColumns(ProfileEdit e) => {
  'craft': e.craft,
  'other_crafts': e.otherCrafts,
  'specialisation': e.specialisation,
  'details': e.details,
  'detail_visibility': {
    for (final v in e.visibility.entries) v.key: v.value.name,
  },
  'skills': [
    for (final s in e.skills) {'id': s.id, 'level': s.level, 'cert': s.cert},
  ],
  'links': [
    for (final l in e.links) {'label': l.label, 'url': l.url},
  ],
  'featured': [
    for (final f in e.featured)
      f.isProject
          ? {'project_id': f.projectId}
          : {'title': f.title, 'url': f.url},
  ],
  'experience': e.experience,
  'work_types': e.workTypes,
  'open_to_travel': e.openToTravel,
};

/// The profile editor's state from the person's row.
ProfileEdit profileEditFrom(Map<String, dynamic> row) {
  List<Object?> list(Object? v) => v is List ? v : const [];
  Map<String, dynamic> map(Object? v) =>
      v is Map ? v.cast<String, dynamic>() : const {};
  return ProfileEdit(
    craft: row['craft'] as String? ?? '',
    otherCrafts: [for (final c in list(row['other_crafts'])) '$c'],
    specialisation: row['specialisation'] as String? ?? '',
    details: {
      for (final MapEntry(:key, :value) in map(row['details']).entries)
        if (value != null)
          key: value is List
              ? [for (final x in value) x as Object]
              : value as Object,
    },
    visibility: {
      for (final MapEntry(:key, :value) in map(
        row['detail_visibility'],
      ).entries)
        key: ?Visibility.values.where((v) => v.name == value).firstOrNull,
    },
    skills: [
      for (final s in list(row['skills']))
        if (s is Map && s['id'] is String)
          PickedSkill(
            s['id'] as String,
            level: s['level'] as String?,
            cert: s['cert'] as String?,
          ),
    ],
    links: [
      for (final l in list(row['links']))
        if (l is Map) ProfileLink('${l['label'] ?? ''}', '${l['url'] ?? ''}'),
    ],
    featured: [
      for (final (i, f) in list(row['featured']).indexed)
        if (f is Map && f['project_id'] is String)
          FeaturedWork.project('f$i', f['project_id'] as String)
        else if (f is Map)
          FeaturedWork.external(
            'f$i',
            '${f['title'] ?? ''}',
            '${f['url'] ?? ''}',
          ),
    ],
    experience: row['experience'] as String?,
    workTypes: [for (final w in list(row['work_types'])) '$w'],
    openToTravel: row['open_to_travel'] as bool? ?? false,
    avatarAlign: Alignment.center,
  );
}
