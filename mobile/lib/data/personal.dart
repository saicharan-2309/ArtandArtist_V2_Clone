import 'e2e/keys.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/notifications/notifications_data.dart';
import 'events.dart';
import 'house.dart';
import 'chat_media.dart';
import 'models.dart';
import 'world.dart';

/// What belongs to the signed-in person: their chats, notifications,
/// interest sent and received, the houses they act for, saved items,
/// blocks and muted chats.
///
/// Null in sample mode; the providers then keep their sample seeds.
class Personal {
  const Personal({
    required this.personId,
    required this.conversations,
    required this.muted,
    required this.notifications,
    required this.unreadNotifications,
    required this.interestsSent,
    required this.withdrawnSent,
    required this.interestsReceived,
    required this.houseInterests,
    required this.houseWithdrawn,
    required this.interestReview,
    required this.memberships,
    required this.saved,
    required this.blocked,
    required this.profile,
    required this.associations,
    required this.eventRequests,
    this.liked = const {},
    this.settings = const {},
    this.houseSettings = const {},
    this.verifiedPhone,
    this.email,
  });

  final String personId;
  final List<Conversation> conversations;
  final Set<String> muted;
  final List<AppNotification> notifications;
  final Set<String> unreadNotifications;

  /// Role id → the note they sent.
  final Map<String, String> interestsSent;
  final Set<String> withdrawnSent;

  /// On their own roles.
  final List<Interest> interestsReceived;

  /// On their houses' roles.
  final List<Interest> houseInterests;
  final List<Interest> houseWithdrawn;

  /// Interest id → 'messaged' or 'notNow'.
  final Map<String, String> interestReview;
  final List<Membership> memberships;
  final Set<String> saved;
  final Set<String> blocked;

  /// Their own `people` row, for the profile editor and availability.
  final Map<String, dynamic> profile;

  /// People on their and their houses' projects, their own records on
  /// others' projects, and records added by their number waiting for them.
  final List<Association> associations;

  /// Their requests to attend, and requests on their events.
  final List<EventRequest> eventRequests;

  /// Posts they liked.
  final Set<String> liked;

  /// Their person_settings row (empty: the defaults).
  final Map<String, dynamic> settings;

  /// Their notification settings per house they act for.
  final Map<String, Map<String, dynamic>> houseSettings;

  /// The mobile number they verified, if any.
  final String? verifiedPhone;

  /// Their account email.
  final String? email;
}

class PersonalNotifier extends Notifier<Personal?> {
  @override
  Personal? build() => null;
  void set(Personal? p) => state = p;
}

final personalProvider = NotifierProvider<PersonalNotifier, Personal?>(
  PersonalNotifier.new,
);

/// Reads the person's own data as them; the access rules keep it to
/// what's theirs and their houses'.
class PersonalRepository {
  SupabaseClient get _db => Supabase.instance.client;

  Future<Personal> load(String me) async {
    final houses = [
      for (final m
          in await _db
              .from('house_members')
              .select('house_id, title, can_issue_credits, role')
              .eq('person_id', me))
        m,
    ];
    final myHouses = {for (final h in houses) h['house_id'] as String};

    final results = await Future.wait([
      _db
          .from('conversation_parties')
          .select(
            'conversation_id, person_id, house_id, last_read_at, muted, cleared_at, '
            'conversations(kind, label, detail, ref_id, media_path, updated_at)',
          ),
      _db
          .from('messages')
          .select(
            // The text is stored encrypted; message_text opens it for the
            // people in the chat.
            'id, conversation_id, sender_id, as_house_id, body:message_text, envelope, '
            'quick_reply, reply_to, unsent_at, media, created_at',
          )
          .order('created_at', ascending: true),
      _db
          .from('notifications')
          .select()
          .order('created_at', ascending: false)
          .limit(200),
      _db
          .from('interests')
          .select(
            'id, role_id, person_id, note, answers, withdrawn, review, created_at, '
            'roles(house_id, author_id)',
          )
          .order('created_at', ascending: false),
      _db.from('saved_items').select('item_id').eq('person_id', me),
      _db.from('blocks').select('blocked_id').eq('blocker_id', me),
      _db.from('people').select(profileColumns).eq('id', me),
      _db
          .rpc<List<dynamic>>('my_profile_details')
          .then((r) => [for (final x in r) (x as Map).cast<String, dynamic>()]),
      _db.from('message_hides').select('message_id'),
    ]);
    final [
      parties,
      messages,
      notes,
      interests,
      saved,
      blocks,
      ownRow,
      ownDetails,
      hides,
    ] = results;
    final hidden = {for (final h in hides) h['message_id'] as String};
    // Messages sent before they were stored readable were locked on the
    // phone: open those here.
    await MessageKeys.prepare(me);
    final opened = await Future.wait([
      for (final m in messages)
        m['body'] != null
            ? Future.value(m['body'] as String)
            : MessageKeys.open(m['envelope']),
    ]);
    final texts = {
      for (final (i, m) in messages.indexed)
        m['id'] as String: m['unsent_at'] != null
            ? Message.unsentText
            : opened[i] ?? cantOpen,
    };
    // The ones they sent become readable on every phone (theirs and the
    // other side's). Only the sender can do this.
    for (final (i, m) in messages.indexed) {
      if (m['body'] == null && m['sender_id'] == me && opened[i] != null) {
        _db
            .rpc<void>(
              'reveal_message',
              params: {'message_id': m['id'], 'plain': opened[i]},
            )
            .catchError((Object e) => debugPrint('Reveal failed: $e'))
            .ignore();
      }
    }
    final own = [
      if (ownRow.firstOrNull case final row?)
        {...row, ...?ownDetails.firstOrNull},
    ];

    // Projects they're on the team of: their own and their houses'.
    final [
      owned,
      housed,
      waiting,
      requests,
      phones,
      likes,
      mySettings,
      houseRows,
    ] = await Future.wait([
      _db.from('projects').select('id').eq('owner_id', me),
      myHouses.isEmpty
          ? Future.value(const <Map<String, dynamic>>[])
          : _db
                .from('project_houses')
                .select('project_id')
                .inFilter('house_id', myHouses.toList()),
      _db
          .rpc<List<dynamic>>('records_waiting_for_me')
          .then((r) => [for (final x in r) (x as Map).cast<String, dynamic>()]),
      _db.from('event_requests').select(),
      _db
          .from('people_private')
          .select('phone, phone_verified_at, email')
          .eq('person_id', me),
      _db.from('post_likes').select('post_id').eq('person_id', me),
      _db.from('person_settings').select().eq('person_id', me),
      _db.from('house_member_settings').select().eq('person_id', me),
    ]);
    final teamProjects = {
      for (final p in owned) p['id'] as String,
      for (final p in housed) p['project_id'] as String,
    };
    final records = await _db
        .from('project_people')
        .select(
          'id, project_id, person_id, name, phone, working_role, department, '
          'credit_state, credit_line, correction, not_me',
        )
        .or(
          [
            'person_id.eq.$me',
            if (teamProjects.isNotEmpty)
              'project_id.in.(${teamProjects.join(',')})',
          ].join(','),
        );
    final phoneRow = phones.firstOrNull;
    final verifiedPhone = phoneRow?['phone_verified_at'] == null
        ? null
        : phoneRow?['phone'] as String?;

    // Chats: my side is me or one of my houses; the other side is who
    // the thread is with.
    final byConversation = <String, List<Map<String, dynamic>>>{};
    for (final p in parties) {
      (byConversation[p['conversation_id'] as String] ??= []).add(p);
    }
    final msgs = <String, List<Map<String, dynamic>>>{};
    for (final m in messages) {
      // Deleted for themselves.
      if (hidden.contains(m['id'])) continue;
      (msgs[m['conversation_id'] as String] ??= []).add(m);
    }
    bool mine(Map<String, dynamic> p) =>
        p['person_id'] == me || myHouses.contains(p['house_id']);
    final conversations = <Conversation>[];
    final muted = <String>{};
    for (final MapEntry(key: id, value: sides) in byConversation.entries) {
      final my = sides.where(mine).firstOrNull;
      final other = sides.where((p) => !identical(p, my)).firstOrNull;
      if (my == null || other == null) continue;
      if (my['muted'] == true) muted.add(id);
      final asHouse = my['house_id'] as String?;
      final c = my['conversations'] as Map<String, dynamic>;
      bool fromMe(Map<String, dynamic> m) => asHouse == null
          ? m['sender_id'] == me && m['as_house_id'] == null
          : m['as_house_id'] == asHouse;
      // Deleted on their side: only what came after.
      final cleared = my['cleared_at'] == null
          ? null
          : DateTime.parse(my['cleared_at'] as String);
      final list = [
        for (final m in msgs[id] ?? const <Map<String, dynamic>>[])
          if (cleared == null ||
              DateTime.parse(m['created_at'] as String).isAfter(cleared))
            m,
      ];
      final readAt = my['last_read_at'] == null
          ? null
          : DateTime.parse(my['last_read_at'] as String);
      final unread = list
          .where(
            (m) =>
                !fromMe(m) &&
                (readAt == null ||
                    DateTime.parse(m['created_at'] as String).isAfter(readAt)),
          )
          .length;
      final last = list.lastOrNull;
      final reply = last != null && !fromMe(last) ? last['quick_reply'] : null;
      conversations.add(
        Conversation(
          id: id,
          withId: (other['person_id'] ?? other['house_id']) as String,
          orgOwned: other['house_id'] != null,
          asId: asHouse,
          updated: WorldRepository.ago(
            DateTime.parse(c['updated_at'] as String),
          ),
          media: WorldRepository.media(c['media_path']),
          context: ThreadContext(
            ThreadKind.values.byName(c['kind'] as String),
            c['label'] as String? ?? '',
            c['detail'] as String? ?? '',
            refId: c['ref_id'] as String?,
          ),
          unread: unread,
          deleted: cleared != null && list.isEmpty,
          action: reply is Map
              ? QuickReply(reply['label'] as String, reply['reply'] as String)
              : null,
          messages: [
            for (final m in list)
              if (ChatMedia.fromJson(m['media']) case final media)
                Message(
                  id: m['id'] as String,
                  fromMe: fromMe(m),
                  // Without a caption the text is only for older versions.
                  text:
                      media != null &&
                          (texts[m['id']] == photoText ||
                              texts[m['id']] == videoText)
                      ? ''
                      : texts[m['id']]!,
                  media: media,
                  time: clock(DateTime.parse(m['created_at'] as String)),
                  encrypted: m['envelope'] != null,
                  replyTo: m['reply_to'] as String?,
                  unsent: m['unsent_at'] != null,
                ),
          ],
        ),
      );
    }
    conversations.sort(
      (a, b) =>
          _order(byConversation, b.id).compareTo(_order(byConversation, a.id)),
    );

    // Interest: sent by me, on my roles, on my houses' roles.
    final sent = <String, String>{};
    final withdrawnSent = <String>{};
    final received = <Interest>[];
    final house = <Interest>[];
    final houseGone = <Interest>[];
    final review = <String, String>{};
    for (final i in interests) {
      final role = i['roles'] as Map<String, dynamic>?;
      final it = Interest(
        id: i['id'] as String,
        personId: i['person_id'] as String,
        opportunityId: i['role_id'] as String,
        time: WorldRepository.ago(DateTime.parse(i['created_at'] as String)),
        note: i['note'] as String?,
        answers: [for (final a in i['answers'] as List? ?? const []) '$a'],
      );
      final gone = i['withdrawn'] == true;
      if (i['person_id'] == me) {
        gone
            ? withdrawnSent.add(it.opportunityId)
            : sent[it.opportunityId] = it.note ?? '';
        continue;
      }
      if (i['review'] case 'messaged') review[it.id] = 'messaged';
      if (i['review'] case 'not_now') review[it.id] = 'notNow';
      if (role?['author_id'] == me && !gone) received.add(it);
      if (myHouses.contains(role?['house_id'])) {
        (gone ? houseGone : house).add(it);
      }
    }

    return Personal(
      personId: me,
      conversations: conversations,
      muted: muted,
      notifications: [for (final n in notes) _note(n)],
      unreadNotifications: {
        for (final n in notes)
          if (n['read_at'] == null) n['id'] as String,
      },
      interestsSent: sent,
      withdrawnSent: withdrawnSent,
      interestsReceived: received,
      houseInterests: house,
      houseWithdrawn: houseGone,
      interestReview: review,
      memberships: [
        for (final h in houses)
          Membership(
            h['house_id'] as String,
            h['title'] as String? ?? '',
            canIssueCredits: h['can_issue_credits'] as bool? ?? false,
            owner: h['role'] == 'owner',
          ),
      ],
      saved: {for (final s in saved) s['item_id'] as String},
      blocked: {for (final b in blocks) b['blocked_id'] as String},
      profile: own.firstOrNull ?? const {},
      verifiedPhone: verifiedPhone,
      liked: {for (final l in likes) l['post_id'] as String},
      settings: mySettings.firstOrNull ?? const {},
      houseSettings: {for (final h in houseRows) h['house_id'] as String: h},
      email: phoneRow?['email'] as String?,
      associations: [
        for (final r in records)
          Association(
            id: r['id'] as String,
            projectId: r['project_id'] as String,
            personId: r['person_id'] as String?,
            name: r['name'] as String?,
            phone: r['phone'] as String?,
            workingRole: r['working_role'] as String,
            department: r['department'] as String? ?? '',
            credit: CreditState.values.byName(r['credit_state'] as String),
            creditLine: r['credit_line'] as String?,
            correction: r['correction'] as String?,
            notMe: r['not_me'] as bool? ?? false,
          ),
        for (final w in waiting)
          Association(
            id: w['id'] as String,
            projectId: w['project_id'] as String,
            name: w['name'] as String?,
            phone: verifiedPhone,
            workingRole: w['working_role'] as String,
            department: w['department'] as String? ?? '',
          ),
      ],
      eventRequests: [
        for (final r in requests)
          EventRequest(
            id: r['id'] as String,
            eventId: r['event_id'] as String,
            personId: r['person_id'] as String,
            email: r['email'] as String? ?? '',
            note: r['note'] as String? ?? '',
            status: switch (r['status']) {
              'confirmed' => EventRequestStatus.confirmed,
              'not_accommodated' => EventRequestStatus.notAccommodated,
              'withdrawn' => EventRequestStatus.withdrawn,
              _ => EventRequestStatus.pending,
            },
          ),
      ],
    );
  }

  static DateTime _order(
    Map<String, List<Map<String, dynamic>>> parties,
    String id,
  ) {
    final c = parties[id]!.first['conversations'] as Map<String, dynamic>;
    return DateTime.parse(c['updated_at'] as String);
  }

  /// Shown for a message this phone can't open: sent to a key it no
  /// longer has.
  static const cantOpen =
      'Older message. It appears once the sender opens the latest Art and Artist.';

  /// "18:40" today, "Yesterday 18:40", otherwise "3d".
  static String clock(DateTime t) {
    final l = t.toLocal();
    final now = DateTime.now();
    final hm =
        '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(l.year, l.month, l.day);
    if (day == today) return hm;
    if (today.difference(day).inDays == 1) return 'Yesterday $hm';
    return WorldRepository.ago(t);
  }

  static AppNotification _note(Map<String, dynamic> n) => AppNotification(
    id: n['id'] as String,
    actorId: (n['actor_person_id'] ?? n['actor_house_id'] ?? '') as String,
    actor: n['actor_label'] as String? ?? '',
    text: n['body'] as String,
    detail: n['detail'] as String?,
    time: WorldRepository.ago(DateTime.parse(n['created_at'] as String)),
    target: switch (n['target_type']) {
      'conversation' => NoteTarget.conversation,
      'interest' => NoteTarget.interest,
      'project' => NoteTarget.project,
      'person' => NoteTarget.person,
      'house_project' => NoteTarget.houseProject,
      'house_invite' => NoteTarget.houseInvite,
      _ => NoteTarget.profile,
    },
    targetId: n['target_id'] as String?,
    toReview: n['to_review'] as bool? ?? false,
    network: n['network'] as bool? ?? false,
    forId: n['house_id'] as String?,
  );
}

final personalRepositoryProvider = Provider<PersonalRepository>(
  (ref) => PersonalRepository(),
);

final dbPersonalProvider = FutureProvider.family<Personal, String>(
  (ref, personId) => ref.read(personalRepositoryProvider).load(personId),
);
