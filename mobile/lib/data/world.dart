import 'package:flutter/painting.dart' show Alignment;

import 'profiles.dart' show WorkImage;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/widgets/app_photo.dart';
import 'models.dart';
import 'sample_data.dart';

/// Everything the app shows that isn't private to one person: people,
/// houses, projects and their credits, roles, events, posts and reviews.
///
/// Built from [Sample] in sample mode, or loaded from the database once
/// someone signs in. [Catalog] reads from it, so screens don't care which.
class World {
  const World({
    required this.people,
    required this.orgs,
    required this.projects,
    required this.opportunities,
    required this.events,
    required this.posts,
    required this.reviews,
    required this.following,
    this.privateRoles = const {},
    this.closedRoles = const {},
  });

  World.sample()
    : people = Sample.people,
      orgs = Sample.orgs,
      projects = Sample.projects,
      opportunities = [...Sample.opportunities, ...Sample.houseOnlyRoles],
      events = Sample.events,
      posts = Sample.posts,
      reviews = Sample.reviews,
      following = Sample.following,
      privateRoles = const {'r-neela-private-0', 'r-neela-private-1'},
      closedRoles = const {};

  final List<Person> people;
  final List<Org> orgs;
  final List<Project> projects;
  final List<Opportunity> opportunities;
  final List<AppEvent> events;
  final List<Post> posts;
  final Map<String, List<FilmReview>> reviews;

  /// Who the viewer follows.
  final Set<String> following;

  /// The viewer's houses' roles kept to the house.
  final Set<String> privateRoles;

  /// The viewer's closed and filled roles, and why.
  final Map<String, String> closedRoles;
}

/// The world the app is showing. The sign-in gate replaces it with the
/// database's once the account is known.
class WorldNotifier extends Notifier<World> {
  @override
  World build() => World.sample();
  void set(World w) => state = w;
}

final worldProvider = NotifierProvider<WorldNotifier, World>(WorldNotifier.new);

/// Reads the world from Supabase as the signed-in person: the access rules
/// decide what's in it (shared projects, open roles, their own and their
/// houses' private ones).
class WorldRepository {
  SupabaseClient get _db => Supabase.instance.client;

  Future<World> load(String personId) async {
    final myHouses = [
      for (final m
          in await _db
              .from('house_members')
              .select('house_id')
              .eq('person_id', personId))
        m['house_id'] as String,
    ];
    final results = await Future.wait([
      _db
          .from('people')
          .select(
            'id, name, headline, craft, city, years_active, languages, verified, '
            'available_from, open_to_work, gear, is_private, photo_path',
          ),
      _db.from('houses').select('id, name, city, about, verification'),
      _db
          .from('projects')
          .select(
            'id, title, public_title, year, format, stage, logline, poster_path, '
            'stills, owner_id, shared, release_date, project_houses(house_id, is_lead)',
          ),
      _db
          .from('project_people')
          .select(
            'project_id, person_id, working_role, department, credit_state',
          )
          .not('person_id', 'is', null),
      _db
          .from('roles')
          .select()
          // Open roles, plus the viewer's own closed ones.
          .or(
            [
              'status.eq.open',
              'author_id.eq.$personId',
              if (myHouses.isNotEmpty) 'house_id.in.(${myHouses.join(',')})',
            ].join(','),
          )
          .order('created_at', ascending: false),
      _db
          .from('events')
          .select(
            'id, type, title, host_person_id, host_house_id, city, venue, '
            'online, link, starts_at, ends_at, summary, cover_path, project_id, '
            'speaker_ids, audience, capacity, closed, cancelled, changed, '
            'interested_count',
          )
          .order('starts_at', ascending: true),
      _db
          .from('posts')
          .select()
          .order('created_at', ascending: false)
          .limit(200),
      _db
          .from('reviews')
          .select('project_id, person_id, stars, body, spoiler, created_at'),
      _db.from('follows').select('person_id').eq('follower_id', personId),
    ]);
    final [
      people,
      houses,
      projects,
      projectPeople,
      roles,
      events,
      posts,
      reviews,
      follows,
    ] = results;

    final credits = <String, List<Credit>>{};
    final added = <String, List<Credit>>{};
    for (final r in projectPeople) {
      final c = Credit(
        r['person_id'] as String,
        r['working_role'] as String,
        r['department'] as String? ?? '',
      );
      final into = r['credit_state'] == 'accepted' ? credits : added;
      (into[r['project_id'] as String] ??= []).add(c);
    }

    final projectList = [for (final p in projects) _project(p, credits, added)];
    final titles = {for (final p in projectList) p.id: p};

    final reviewMap = <String, List<FilmReview>>{};
    for (final r in reviews) {
      (reviewMap[r['project_id'] as String] ??= []).add(
        FilmReview(
          personId: r['person_id'] as String,
          stars: (r['stars'] as num).toDouble(),
          text: r['body'] as String? ?? '',
          hoursAgo: DateTime.now()
              .difference(DateTime.parse(r['created_at'] as String))
              .inHours,
          spoiler: r['spoiler'] as bool? ?? false,
        ),
      );
    }

    return World(
      people: [for (final p in people) _person(p)],
      orgs: [
        for (final h in houses)
          Org(
            id: h['id'] as String,
            name: h['name'] as String,
            city: h['city'] as String? ?? '',
            about: h['about'] as String? ?? '',
            verified: h['verification'] == 'verified',
          ),
      ],
      projects: projectList,
      opportunities: [for (final r in roles) _role(r, titles)],
      events: [for (final e in events) _event(e)],
      posts: [for (final p in posts) _post(p)],
      reviews: reviewMap,
      following: {
        for (final f in follows)
          if (f['person_id'] case final String id) id,
      },
      privateRoles: {
        for (final r in roles)
          if (r['visibility'] == 'private') r['id'] as String,
      },
      closedRoles: {
        for (final r in roles)
          if (r['status'] != 'open')
            r['id'] as String:
                r['closed_reason'] as String? ??
                (r['status'] == 'filled' ? 'Filled' : 'Closed'),
      },
    );
  }

  /// 'sample/people/kiran.jpg' → the bundled image; anything else is a
  /// photo in storage.
  static Media? media(Object? path) {
    if (path is! String || path.isEmpty) return null;
    if (path.startsWith('sample/')) {
      final p = path.substring('sample/'.length);
      return Media(p.substring(0, p.lastIndexOf('.')));
    }
    return Media.stored(path);
  }

  static List<String> _strings(Object? v) =>
      v is List ? [for (final x in v) '$x'] : const [];

  static Person _person(Map<String, dynamic> p) {
    final from = p['available_from'] as String?;
    return Person(
      id: p['id'] as String,
      name: p['name'] as String,
      role: p['headline'] as String? ?? '',
      craft: p['craft'] as String? ?? '',
      city: p['city'] as String? ?? '',
      years: p['years_active'] as int? ?? 0,
      languages: _strings(p['languages']),
      verified: p['verified'] as bool? ?? false,
      availableFrom: from == null ? null : _dayMonth(DateTime.parse(from)),
      openToWork: p['open_to_work'] as bool? ?? false,
      gear: p['gear'] as String?,
      isPrivate: p['is_private'] as bool? ?? false,
      chosenPhoto: media(p['photo_path']),
    );
  }

  static Project _project(
    Map<String, dynamic> p,
    Map<String, List<Credit>> credits,
    Map<String, List<Credit>> added,
  ) {
    final houses = [...(p['project_houses'] as List? ?? const [])]
      ..sort(
        (a, b) =>
            (b['is_lead'] == true ? 1 : 0) - (a['is_lead'] == true ? 1 : 0),
      );
    final poster = media(p['poster_path']);
    final id = p['id'] as String;
    final release = p['release_date'] as String?;
    return Project(
      id: id,
      title: (p['public_title'] ?? p['title']) as String,
      year: p['year'] as String? ?? '',
      format: p['format'] as String? ?? '',
      stage: p['stage'] as String? ?? 'Development',
      media: poster ?? const Media(''),
      poster: poster != null,
      orgIds: [for (final h in houses) h['house_id'] as String],
      ownerId: p['owner_id'] as String?,
      logline: p['logline'] as String? ?? '',
      credits: credits[id] ?? const [],
      added: added[id] ?? const [],
      releaseDate: release == null ? null : DateTime.parse(release),
      shared: p['shared'] as bool? ?? false,
      stills: [for (final s in _strings(p['stills'])) ?media(s)],
    );
  }

  static Opportunity _role(
    Map<String, dynamic> r,
    Map<String, Project> projects,
  ) {
    final project = projects[r['project_id']];
    final closes = r['closes_on'] as String?;
    return Opportunity(
      id: r['id'] as String,
      kind: OpportunityKind.values.byName(r['kind'] as String),
      role: r['title'] as String,
      project: project?.title ?? r['project_label'] as String? ?? '',
      projectType: r['project_type'] as String? ?? '',
      city: r['city'] as String? ?? '',
      dates: r['dates'] as String? ?? '',
      compensation: r['compensation'] as String? ?? '',
      paid: r['paid'] as bool? ?? true,
      stage: r['stage'] as String? ?? '',
      about: r['about'] as String? ?? '',
      media: media(r['media_path']) ?? project?.media ?? const Media(''),
      postedAgo: ago(DateTime.parse(r['created_at'] as String)),
      orgId: r['house_id'] as String?,
      authorId: r['author_id'] as String?,
      closesInDays: closes == null
          ? null
          : DateTime.parse(closes).difference(_today()).inDays,
      language: r['language'] as String?,
      lookingFor: _strings(r['looking_for']),
      questions: _strings(r['questions']),
      highlight: r['highlight'] as String?,
      forCrafts: _strings(r['for_crafts']),
      allowDM: r['allow_dm'] as bool?,
    );
  }

  static AppEvent _event(Map<String, dynamic> e) {
    final cover = media(e['cover_path']);
    final end = e['ends_at'] as String?;
    return AppEvent(
      id: e['id'] as String,
      type: EventType.values.byName(e['type'] as String),
      title: e['title'] as String,
      hostId: (e['host_house_id'] ?? e['host_person_id']) as String,
      city: e['city'] as String? ?? '',
      venue: e['venue'] as String? ?? '',
      start: DateTime.parse(e['starts_at'] as String).toLocal(),
      end: end == null ? null : DateTime.parse(end).toLocal(),
      summary: e['summary'] as String? ?? '',
      media: cover ?? const Media(''),
      hasCover: cover != null,
      projectId: e['project_id'] as String?,
      speakerIds: _strings(e['speaker_ids']),
      interestedCount: e['interested_count'] as int? ?? 0,
      capacity: e['capacity'] as int?,
      cancelled: e['cancelled'] as bool? ?? false,
      closed: e['closed'] as bool? ?? false,
      changed: e['changed'] as bool? ?? false,
      online: e['online'] as bool? ?? false,
      link: e['link'] as String?,
      audience: _strings(e['audience']),
    );
  }

  static Post _post(Map<String, dynamic> p) => Post(
    id: p['id'] as String,
    authorId: (p['author_id'] ?? p['author_house_id']) as String,
    time: ago(DateTime.parse(p['created_at'] as String)),
    text: p['body'] as String? ?? '',
    likes: p['like_count'] as int? ?? 0,
    comments: p['comment_count'] as int? ?? 0,
    project: p['project_label'] as String?,
    media: [
      for (final m in p['media'] as List? ?? const [])
        ?media((m as Map)['path']),
    ],
    aspect: (p['aspect'] as num?)?.toDouble() ?? 0.8,
    videoDuration: p['video_duration'] as String?,
  );

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _dayMonth(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  /// "8m", "3h", "2d", "3w", "4mo", as the sample data writes times.
  static String ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h';
    if (d.inDays < 7) return '${d.inDays}d';
    if (d.inDays < 30) return '${d.inDays ~/ 7}w';
    return '${d.inDays ~/ 30}mo';
  }
}

final worldRepositoryProvider = Provider<WorldRepository>(
  (ref) => WorldRepository(),
);

/// The people columns a profile shows. `details` isn't readable directly:
/// each viewer gets the ones they may see from `profile_details`.
const profileColumns =
    'id, name, headline, craft, other_crafts, specialisation, city, '
    'years_active, languages, bio, gear, photo_path, photo_focus, cover, '
    'is_private, verified, open_to_work, available_from, work_where, '
    'open_to_travel, work_types, experience, intents, skills, links, '
    'featured, work_images, reel, onboarded_at';

/// One person's row, for what their profile shows beyond [World]: bio,
/// portfolio, skills, the details the viewer may see, links and reel.
/// Loaded when the profile opens.
final personRowProvider = FutureProvider.family<Map<String, dynamic>?, String>((
  ref,
  id,
) async {
  final db = Supabase.instance.client;
  final [rows, details] = await Future.wait([
    db.from('people').select(profileColumns).eq('id', id),
    db.rpc<dynamic>('profile_details', params: {'person': id}),
  ]);
  final row = (rows as List).firstOrNull as Map<String, dynamic>?;
  return row == null ? null : {...row, 'details': details ?? const {}};
});

/// A portfolio as the database keeps it: `[{path, caption, x, y}]`.
List<WorkImage> workImagesFrom(Object? v) => [
  if (v is List)
    for (final w in v)
      if (w is Map)
        if (WorldRepository.media(w['path']) case final m?)
          WorkImage(
            m,
            '${w['caption'] ?? ''}',
            align: Alignment(
              (w['x'] as num?)?.toDouble() ?? 0,
              (w['y'] as num?)?.toDouble() ?? 0,
            ),
          ),
];

/// The database's world as [personId] sees it.
final dbWorldProvider = FutureProvider.family<World, String>(
  (ref, personId) => ref.read(worldRepositoryProvider).load(personId),
);
