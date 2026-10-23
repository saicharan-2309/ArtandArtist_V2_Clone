// Writes ../supabase/seed.sql from the app's sample world, so the dev
// database shows exactly what the app shows today.
//
//   flutter test tool/seed_export_test.dart
//
// Times are written relative to `now()` ("3h" becomes now() - 3 hours), so
// the seed stays fresh whenever it is loaded.
import 'dart:convert';
import 'dart:io';

import 'package:artonym/core/widgets/app_photo.dart';
import 'package:artonym/data/events.dart';
import 'package:artonym/data/house.dart';
import 'package:artonym/data/profiles.dart';
import 'package:artonym/data/sample_data.dart';
import 'package:artonym/features/entry/entry_state.dart';
import 'package:artonym/features/notifications/notifications_data.dart';
import 'package:artonym/features/profile/profile_data.dart';
import 'package:artonym/features/profile/profile_fields.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _out = StringBuffer();
final _orgIds = {for (final o in Sample.orgs) o.id};

String q(String? s) => s == null ? 'null' : "'${s.replaceAll("'", "''")}'";
String b(bool v) => v ? 'true' : 'false';
String arr(Iterable<String> xs) =>
    xs.isEmpty ? "'{}'::text[]" : 'array[${xs.map(q).join(', ')}]::text[]';
String media(Media? m) => m == null
    ? 'null'
    : q(Media.asset(m.path).replaceFirst('assets/images/', 'sample/'));

/// "3h", "2d", "Yesterday 18:40" → an SQL timestamp relative to now().
String ago(String t, {int fallbackMinutes = 0}) {
  final s = t.trim().toLowerCase();
  final m = RegExp(r'^(\d+)\s*(m|h|d|w|mo)$').firstMatch(s);
  if (m != null) {
    final n = m.group(1);
    final unit = switch (m.group(2)) {
      'm' => 'minutes',
      'h' => 'hours',
      'd' => 'days',
      'w' => 'weeks',
      _ => 'months',
    };
    return "now() - interval '$n $unit'";
  }
  if (s == 'now' || s == 'just now') return 'now()';
  final y = RegExp(r'^yesterday (\d{1,2}):(\d{2})$').firstMatch(s);
  if (y != null)
    return _ist(-1, int.parse(y.group(1)!), int.parse(y.group(2)!));
  final hm = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s);
  if (hm != null)
    return _ist(0, int.parse(hm.group(1)!), int.parse(hm.group(2)!));
  return "now() - interval '$fallbackMinutes minutes'";
}

/// A wall-clock time in India, [days] from today.
String _ist(int days, int hour, int minute) =>
    "((date_trunc('day', now() at time zone 'Asia/Kolkata') + interval '$days days $hour hours $minute minutes') at time zone 'Asia/Kolkata')";

String at(DateTime d) {
  final today = DateTime(Sample.now.year, Sample.now.month, Sample.now.day);
  final day = DateTime(d.year, d.month, d.day);
  return _ist(day.difference(today).inDays, d.hour, d.minute);
}

String date(DateTime d) => '(${at(d)})::date';

String js(Object? v) => '${q(jsonEncode(v))}::jsonb';

String path(Media m) =>
    Media.asset(m.path).replaceFirst('assets/images/', 'sample/');

const _accounts = ['kiran', 'tara', 'aditi'];

/// What the profile editor holds for a person: the signed-in samples have
/// the full editor state; everyone else has the profile's skills and links.
Map<String, String> profileColumns(String id) {
  final x = Profiles.extra(id);
  final work = Profiles.portfolios[id] ?? const [];
  final cols = <String, String>{
    'work_images': js([
      for (final w in work)
        {
          'path': path(w.media),
          'caption': w.caption,
          'x': w.align.x,
          'y': w.align.y,
        },
    ]),
    'reel': x.reel == null
        ? 'null'
        : js({
            'title': x.reel!.title,
            'cover': path(x.reel!.cover),
            'duration': x.reel!.duration,
            'url': x.reel!.url,
          }),
    'skills': js([
      for (final k in x.skills) {'label': k.label, 'note': k.note},
    ]),
    'details': js({for (final d in x.details) d.label: d.value}),
    'links': js([
      for (final l in x.links) {'label': l, 'url': l},
    ]),
    'featured': js([
      for (final l in x.workLinks) {'title': l},
    ]),
  };
  if (!_accounts.contains(id)) return cols;
  final c = viewer(id);
  final e = c.read(viewerEditProfileProvider);
  final a = c.read(availabilityProvider);
  return {
    ...cols,
    'other_crafts': arr(e.otherCrafts),
    'specialisation': q(e.specialisation),
    'details': js(e.details),
    'detail_visibility': js({
      for (final v in e.visibility.entries) v.key: v.value.name,
    }),
    'skills': js([
      for (final k in e.skills) {'id': k.id, 'level': k.level, 'cert': k.cert},
    ]),
    'links': js([
      for (final l in e.links) {'label': l.label, 'url': l.url},
    ]),
    'featured': js([
      for (final f in e.featured)
        f.isProject
            ? {'project_id': f.projectId}
            : {'title': f.title, 'url': f.url},
    ]),
    'experience': q(e.experience),
    'work_types': arr(e.workTypes),
    'open_to_travel': b(e.openToTravel),
    'work_where': q(a.where),
    'intents': arr(c.read(intentsProvider)),
  };
}

void insert(
  String table,
  List<String> cols,
  List<List<String>> rows, {
  String onConflict = 'on conflict do nothing',
}) {
  if (rows.isEmpty) return;
  _out
    ..writeln('insert into public.$table (${cols.join(', ')}) values')
    ..writeln(rows.map((r) => '  (${r.join(', ')})').join(',\n'))
    ..writeln('$onConflict;')
    ..writeln();
}

/// "3 Oct" → a date this year, or null.
String? dayMonth(String? s) {
  if (s == null) return null;
  const months = [
    'jan',
    'feb',
    'mar',
    'apr',
    'may',
    'jun',
    'jul',
    'aug',
    'sep',
    'oct',
    'nov',
    'dec',
  ];
  final m = RegExp(r'^(\d{1,2}) ([A-Za-z]{3})').firstMatch(s.trim());
  if (m == null) return null;
  final mon = months.indexOf(m.group(2)!.toLowerCase()) + 1;
  if (mon == 0) return null;
  final d = DateTime(Sample.now.year, mon, int.parse(m.group(1)!));
  return "'${d.toIso8601String().substring(0, 10)}'::date";
}

ProviderContainer viewer(String id) {
  Sample.viewerId = id;
  return ProviderContainer();
}

void main() {
  test('export seed', () {
    _out
      ..writeln(
        '-- Generated by mobile/tool/seed_export_test.dart. Do not edit by hand.',
      )
      ..writeln(
        '-- The sample world: people, houses, projects, roles, chats and more.',
      )
      ..writeln();

    // People, plus the two house owners the house settings name.
    final emails = {
      'kiran': 'kiran+clerk_test@example.com',
      'aditi': 'aditi+clerk_test@example.com',
      'tara': 'tara+clerk_test@example.com',
    };
    insert(
      'people',
      [
        'id',
        'name',
        'headline',
        'craft',
        'city',
        'years_active',
        'languages',
        'bio',
        'gear',
        'photo_path',
        'is_private',
        'verified',
        'open_to_work',
        'available_from',
        'onboarded_at',
      ],
      [
        for (final p in Sample.people)
          [
            q(p.id),
            q(p.name),
            q(p.role),
            q(p.craft),
            q(p.city),
            '${p.years}',
            arr(p.languages),
            q(Profiles.bios[p.id] ?? ''),
            q(p.gear),
            media(p.photo),
            b(p.isPrivate),
            b(p.verified),
            b(p.isAvailable),
            dayMonth(p.availableFrom) ?? 'null',
            'now()',
          ],
        for (final (id, name) in const [
          ('rajeev', 'Rajeev Menon'),
          ('susan', 'Susan Mathew'),
        ])
          [
            q(id),
            q(name),
            q('Producer'),
            q('production'),
            q('Hyderabad'),
            '15',
            "'{}'::text[]",
            "''",
            'null',
            'null',
            'true',
            'true',
            'false',
            'null',
            'now()',
          ],
      ],
    );
    for (final p in Sample.people) {
      final cols = profileColumns(p.id);
      _out
        ..writeln('update public.people set')
        ..writeln(
          cols.entries.map((e) => '  ${e.key} = ${e.value}').join(',\n'),
        )
        ..writeln('where id = ${q(p.id)};')
        ..writeln();
    }
    insert(
      'people_private',
      ['person_id', 'email'],
      [
        for (final e in emails.entries) [q(e.key), q(e.value)],
      ],
    );

    // Settings and agreements for the accounts people sign in as. Tara
    // agreed to an older version of the Terms.
    insert(
      'person_settings',
      ['person_id', 'product_emails'],
      [
        for (final who in _accounts) [q(who), b(who == 'kiran')],
      ],
    );
    insert(
      'consents',
      ['person_id', 'document', 'version', 'accepted_at'],
      [
        for (final who in _accounts)
          for (final doc in const ['terms', 'privacy', 'guidelines', 'age'])
            [
              q(who),
              q(doc),
              q(
                doc == 'age'
                    ? 'confirmed'
                    : who == 'tara' && doc == 'terms'
                    ? 'Draft 0.2'
                    : 'Draft 0.3',
              ),
              "now() - interval '30 days'",
            ],
      ],
    );

    insert(
      'houses',
      ['id', 'name', 'city', 'about', 'verification', 'verified_at'],
      [
        for (final o in Sample.orgs)
          [
            q(o.id),
            q(o.name),
            q(o.city),
            q(o.about),
            q(o.verified ? 'verified' : 'pending'),
            o.verified ? 'now()' : 'null',
          ],
      ],
    );

    // Who acts for each house (`Z7`): an owner, and Aditi as a member.
    insert(
      'house_members',
      ['house_id', 'person_id', 'role', 'title', 'can_issue_credits'],
      [
        [q('konark'), q('rajeev'), q('owner'), q('Owner'), 'true'],
        [q('tidewater'), q('susan'), q('owner'), q('Owner'), 'true'],
        for (final m in viewer('aditi').read(membershipsProvider))
          [
            q(m.orgId),
            q('aditi'),
            q('member'),
            q(m.role),
            b(m.orgId == 'konark' && m.canIssueCredits),
          ],
      ],
    );

    insert(
      'projects',
      [
        'id',
        'title',
        'public_title',
        'year',
        'format',
        'stage',
        'logline',
        'poster_path',
        'stills',
        'owner_id',
        'shared',
        'release_date',
      ],
      [
        for (final p in Sample.projects)
          [
            q(p.id),
            q(p.title),
            p.shared ? q(p.title) : 'null',
            q(p.year),
            q(p.format),
            q(p.stage),
            q(p.logline),
            p.poster ? media(p.media) : 'null',
            p.stills.isEmpty
                ? "'{}'::text[]"
                : 'array[${p.stills.map(media).join(', ')}]::text[]',
            q(p.ownerId),
            b(p.shared),
            p.releaseDate == null ? 'null' : date(p.releaseDate!),
          ],
      ],
    );
    insert(
      'project_houses',
      ['project_id', 'house_id', 'is_lead'],
      [
        for (final p in Sample.projects)
          for (final (i, o) in p.orgIds.indexed) [q(p.id), q(o), b(i == 0)],
      ],
    );

    final c = viewer('aditi');
    insert(
      'project_people',
      [
        'id',
        'project_id',
        'person_id',
        'name',
        'phone',
        'working_role',
        'department',
        'credit_state',
        'credit_line',
        'correction',
        'issued_at',
        'accepted_at',
      ],
      [
        for (final a in c.read(associationsProvider))
          [
            q(a.id),
            q(a.projectId),
            q(a.personId),
            q(a.name),
            q(a.phone),
            q(a.workingRole),
            q(a.department),
            q(a.credit.name),
            q(a.creditLine),
            q(a.correction),
            a.credit == CreditState.none ? 'null' : "now() - interval '2 days'",
            a.credit == CreditState.accepted
                ? "now() - interval '1 day'"
                : 'null',
          ],
      ],
    );

    // Sameer asked for his Neeli Raat credit to be corrected.
    insert(
      'credit_requests',
      ['project_person_id', 'person_id', 'kind', 'reason', 'created_at'],
      [
        for (final a in c.read(associationsProvider))
          if (a.correction != null)
            [
              q(a.id),
              q(a.personId),
              q('correction'),
              q(a.correction),
              "now() - interval '5 hours'",
            ],
      ],
    );
    insert(
      'house_member_settings',
      ['house_id', 'person_id'],
      [
        for (final m in c.read(membershipsProvider)) [q(m.orgId), q('aditi')],
      ],
    );

    // Roles: open ones and the two Konark keeps to itself.
    final private = c.read(privateRolesProvider);
    final byTitle = {for (final p in Sample.projects) p.title: p.id};
    String? projectFor(String label) =>
        byTitle[label] ??
        byTitle.entries
            .where((e) => label.startsWith('${e.key} '))
            .map((e) => e.value)
            .firstOrNull;
    insert(
      'roles',
      [
        'id',
        'kind',
        'title',
        'project_id',
        'project_label',
        'project_type',
        'house_id',
        'author_id',
        'city',
        'dates',
        'compensation',
        'paid',
        'stage',
        'about',
        'media_path',
        'language',
        'looking_for',
        'questions',
        'for_crafts',
        'highlight',
        'allow_dm',
        'visibility',
        'closes_on',
        'created_at',
      ],
      [
        for (final o in [...Sample.opportunities, ...Sample.houseOnlyRoles])
          [
            q(o.id),
            q(o.kind.name),
            q(o.role),
            q(projectFor(o.project)),
            q(o.project),
            q(o.projectType),
            q(o.orgId),
            q(o.orgId == null ? o.authorId : null),
            q(o.city),
            q(o.dates),
            q(o.compensation),
            b(o.paid),
            q(o.stage),
            q(o.about),
            media(o.media),
            q(o.language),
            arr(o.lookingFor),
            arr(o.questions),
            arr(o.forCrafts),
            q(o.highlight),
            o.allowDM == null ? 'null' : b(o.allowDM!),
            q(private.contains(o.id) ? 'private' : 'open'),
            o.closesInDays == null
                ? 'null'
                : 'current_date + ${o.closesInDays}',
            ago(o.postedAgo, fallbackMinutes: 60),
          ],
      ],
    );

    final interests = [
      for (final i in viewer('kiran').let((_) => Sample.interestsReceived))
        (i, false),
      for (final i in c.read(houseInterestsProvider)) (i, false),
      for (final i in HouseInterests.withdrawn) (i, true),
    ];
    insert(
      'interests',
      [
        'id',
        'role_id',
        'person_id',
        'note',
        'answers',
        'withdrawn',
        'created_at',
      ],
      [
        for (final (i, gone) in interests)
          [
            q(i.id),
            q(i.opportunityId),
            q(i.personId),
            q(i.note),
            arr(i.answers),
            b(gone),
            ago(i.time, fallbackMinutes: 120),
          ],
      ],
    );

    // Events, their requests, and the sample "interested" counts.
    insert(
      'events',
      [
        'id',
        'type',
        'title',
        'host_person_id',
        'host_house_id',
        'city',
        'venue',
        'online',
        'joining_url',
        'link',
        'starts_at',
        'ends_at',
        'summary',
        'cover_path',
        'project_id',
        'speaker_ids',
        'audience',
        'capacity',
        'closed',
        'cancelled',
        'changed',
        'interested_count',
      ],
      [
        for (final e in Sample.events)
          [
            q(e.id),
            q(e.type.name),
            q(e.title),
            q(_orgIds.contains(e.hostId) ? null : e.hostId),
            q(_orgIds.contains(e.hostId) ? e.hostId : null),
            q(e.city),
            q(e.venue),
            b(e.online),
            q(e.joiningUrl),
            q(e.link),
            at(e.start),
            e.end == null ? 'null' : at(e.end!),
            q(e.summary),
            e.hasCover ? media(e.media) : 'null',
            q(e.projectId),
            arr(e.speakerIds),
            arr(e.audience),
            '${e.capacity ?? 'null'}',
            b(e.closed),
            b(e.cancelled),
            b(e.changed),
            '${e.interestedCount}',
          ],
      ],
    );
    insert(
      'event_requests',
      ['id', 'event_id', 'person_id', 'email', 'note', 'status'],
      [
        for (final r in c.read(eventRequestsProvider))
          [
            q(r.id),
            q(r.eventId),
            q(r.personId),
            q(r.email),
            q(r.note),
            q(switch (r.status) {
              EventRequestStatus.notAccommodated => 'not_accommodated',
              final s => s.name,
            }),
          ],
      ],
    );

    insert(
      'posts',
      [
        'id',
        'author_id',
        'author_house_id',
        'body',
        'project_label',
        'media',
        'aspect',
        'video_duration',
        'like_count',
        'comment_count',
        'created_at',
      ],
      [
        for (final p in Sample.posts)
          [
            q(p.id),
            q(_orgIds.contains(p.authorId) ? null : p.authorId),
            q(_orgIds.contains(p.authorId) ? p.authorId : null),
            q(p.text),
            q(p.project),
            q(
              '[${p.media.map((m) => '{"path":"${Media.asset(m.path).replaceFirst('assets/images/', 'sample/')}"}').join(',')}]',
            ),
            '${p.aspect}',
            q(p.videoDuration),
            '${p.likes}',
            '${p.comments}',
            ago(p.time, fallbackMinutes: 180),
          ],
      ],
    );

    insert(
      'reviews',
      ['project_id', 'person_id', 'stars', 'body', 'spoiler', 'created_at'],
      [
        for (final e in Sample.reviews.entries)
          for (final r in e.value)
            [
              q(e.key),
              q(r.personId),
              '${r.stars}',
              q(r.text),
              b(r.spoiler),
              "now() - interval '${r.hoursAgo} hours'",
            ],
      ],
    );

    insert(
      'follows',
      ['follower_id', 'person_id'],
      [
        for (final who in const ['kiran', 'tara', 'aditi'])
          for (final f in Sample.following)
            if (f != who) [q(who), q(f)],
      ],
    );

    // Conversations from each sample account's side. The same thread seen
    // from both sides (Kiran and Konark) is kept once.
    final seen = <String>{};
    final convs = <List<String>>[];
    final parties = <List<String>>[];
    final msgs = <List<String>>[];
    for (final who in const ['kiran', 'tara', 'aditi']) {
      Sample.viewerId = who;
      for (final t in Sample.conversations) {
        final mine = t.asId == null ? 'p:$who' : 'h:${t.asId}';
        final theirs = _orgIds.contains(t.withId)
            ? 'h:${t.withId}'
            : 'p:${t.withId}';
        final key =
            ([mine, theirs]..sort()).join('|') + (t.context.refId ?? '');
        if (!seen.add(key)) continue;
        convs.add([
          q(t.id),
          q(t.context.kind.name),
          q(t.context.label),
          q(t.context.detail),
          q(t.context.refId),
          media(t.media),
          ago(t.updated, fallbackMinutes: 30),
        ]);
        List<String> party(String p, {required bool me}) => [
          q(t.id),
          q(p.startsWith('p:') ? p.substring(2) : null),
          q(p.startsWith('h:') ? p.substring(2) : null),
          // Unread messages are the last ones after the read mark.
          me && t.unread > 0 ? "now() - interval '1 day'" : 'now()',
        ];
        parties
          ..add(party(mine, me: true))
          ..add(party(theirs, me: false));
        final n = t.messages.length;
        for (final (i, m) in t.messages.indexed) {
          final from = m.fromMe ? mine : theirs;
          final last = i == n - 1 && !m.fromMe && t.action != null;
          msgs.add([
            last
                ? js({'label': t.action!.label, 'reply': t.action!.reply})
                : 'null',
            q('${t.id}-${m.id}'), q(t.id),
            q(from.startsWith('p:') ? from.substring(2) : null),
            q(from.startsWith('h:') ? from.substring(2) : null), q(m.text),
            // Older messages first; unread ones land after the read mark.
            i >= n - t.unread && m.fromMe == false && t.unread > 0
                ? "now() - interval '${n - i} minutes'"
                : ago(m.time, fallbackMinutes: 60 * 24 + (n - i) * 30),
          ]);
        }
      }
    }
    insert('conversations', [
      'id',
      'kind',
      'label',
      'detail',
      'ref_id',
      'media_path',
      'updated_at',
    ], convs);
    insert('conversation_parties', [
      'conversation_id',
      'person_id',
      'house_id',
      'last_read_at',
    ], parties);
    insert(
      'messages',
      [
        'quick_reply',
        'id',
        'conversation_id',
        'sender_id',
        'as_house_id',
        'body',
        'created_at',
      ],
      msgs,
      onConflict:
          'on conflict (id) do update set quick_reply = excluded.quick_reply',
    );

    // Notifications for Kiran, Tara and Konark.
    final notes = <String, (AppNotification, String)>{};
    for (final who in const ['kiran', 'tara', 'aditi']) {
      for (final n in viewer(who).read(notificationsProvider)) {
        notes.putIfAbsent(n.id, () => (n, who));
      }
    }
    final unread = c.read(unreadIdsProvider);
    insert(
      'notifications',
      [
        'id',
        'person_id',
        'house_id',
        'actor_person_id',
        'actor_house_id',
        'actor_label',
        'body',
        'detail',
        'target_type',
        'target_id',
        'to_review',
        'network',
        'read_at',
        'created_at',
      ],
      [
        for (final (n, who) in notes.values)
          [
            q(n.id),
            q(n.forId == null ? who : null),
            q(n.forId),
            q(_orgIds.contains(n.actorId) ? null : n.actorId),
            q(_orgIds.contains(n.actorId) ? n.actorId : null),
            q(n.actor),
            q(n.text),
            q(n.detail),
            q(switch (n.target) {
              NoteTarget.houseProject => 'house_project',
              final t => t.name,
            }),
            q(n.targetId),
            b(n.toReview),
            b(n.network),
            unread.contains(n.id) ? 'null' : 'now()',
            ago(n.time, fallbackMinutes: 90),
          ],
      ],
    );

    File('../supabase/seed.sql').writeAsStringSync(_out.toString());
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
