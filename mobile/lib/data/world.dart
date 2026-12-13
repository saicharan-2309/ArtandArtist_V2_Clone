import 'package:flutter/painting.dart' show Alignment;

import 'profiles.dart' show WorkImage;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/widgets/app_photo.dart';
import '../features/profile/profile_fields.dart' show craftCatalog;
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
    this.live = false,
    this.pages = const {},
    this.complete = const {},
    this.listed,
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
      closedRoles = const {},
      live = false,
      pages = const {},
      complete = const {},
      listed = null;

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

  /// Loaded from the database (a page at a time); the sample is whole.
  final bool live;

  /// How many of each kind ([WorldKind]) have been paged in, as the offset
  /// of the next page.
  final Map<WorldKind, int> pages;

  /// Kinds with nothing more to page in.
  final Set<WorldKind> complete;

  /// People who may be listed (Discover, "People near you", a house's
  /// crew suggestions): those the server's listing or search gave, which
  /// leave out anyone who turned off "Show me in search". Others are here
  /// only because something names them (a chat, a follower, a credit).
  /// Null: everyone here (the sample).
  final Set<String>? listed;

  /// [other] on top of this: its items replace ones with the same id.
  World merge(World other) {
    List<T> join<T>(List<T> mine, List<T> theirs, String Function(T) id) {
      final ids = {for (final t in theirs) id(t)};
      return [
        for (final t in mine)
          if (!ids.contains(id(t))) t,
        ...theirs,
      ];
    }

    return World(
      people: join(people, other.people, (p) => p.id),
      orgs: join(orgs, other.orgs, (o) => o.id),
      projects: join(projects, other.projects, (p) => p.id),
      opportunities: join(opportunities, other.opportunities, (o) => o.id),
      events: join(events, other.events, (e) => e.id),
      posts: join(posts, other.posts, (p) => p.id),
      reviews: {...reviews, ...other.reviews},
      following: {...following, ...other.following},
      privateRoles: {...privateRoles, ...other.privateRoles},
      closedRoles: {...closedRoles, ...other.closedRoles},
      live: live || other.live,
      pages: {
        ...pages,
        for (final MapEntry(:key, :value) in other.pages.entries)
          key: value > (pages[key] ?? 0) ? value : pages[key]!,
      },
      complete: {...complete, ...other.complete},
      listed: listed == null && other.listed == null
          ? null
          : {...?listed, ...?other.listed},
    );
  }

  /// Whether [id] of [kind] is here.
  bool has(WorldKind kind, String id) => switch (kind) {
    WorldKind.people => people.any((p) => p.id == id),
    WorldKind.houses => orgs.any((o) => o.id == id),
    WorldKind.projects => projects.any((p) => p.id == id),
    WorldKind.roles => opportunities.any((o) => o.id == id),
    WorldKind.events => events.any((e) => e.id == id),
    WorldKind.posts => posts.any((p) => p.id == id),
  };
}

/// What the world holds, as the database pages it.
enum WorldKind { people, houses, projects, roles, events, posts }

/// The world the app is showing. The sign-in gate replaces it with the
/// database's first page once the account is known; anything else is
/// fetched when something asks for it ([want]) or a list scrolls on
/// ([more]).
class WorldNotifier extends Notifier<World> {
  @override
  World build() => World.sample();
  void set(World w) {
    _asked.clear();
    _missing.clear();
    state = w;
  }

  /// The world as the sign-in gate last loaded it.
  World? loaded;

  /// Starts from a freshly loaded world (a new sign-in or a reload). The
  /// same one again changes nothing, keeping what was merged since.
  void setLoaded(World w) {
    if (identical(w, loaded)) return;
    loaded = w;
    set(w);
  }

  WorldRepository get _repo => ref.read(worldRepositoryProvider);

  /// Ids already fetched or being fetched, so each is asked for once.
  final _asked = <String>{};

  /// Ids the database didn't have (deleted, or hidden from this viewer).
  final _missing = <String>{};

  final _wanted = <WorldKind?, Set<String>>{};
  bool _scheduled = false;
  final _done = <String, Completer<void>>{};

  /// Whether [id] was looked for as [kind] and isn't there.
  bool isMissing(WorldKind kind, String id) =>
      _missing.contains('${kind.name}:$id') || _missing.contains('null:$id');

  /// Asks for [id] (of [kind], or of any kind when null) to be fetched,
  /// batched with other asks in the same moment. Safe to call while
  /// building: the fetch starts afterwards. Completes when it's in.
  Future<void> want(WorldKind? kind, String id) {
    if (!state.live || id.isEmpty) return Future.value();
    if (kind != null && state.has(kind, id)) return Future.value();
    // A house id asked for as a person isn't missing as a house.
    final key = '${kind?.name}:$id';
    final done = _done[key];
    if (done != null) return done.future;
    if (_missing.contains(key) || !_asked.add(key)) return Future.value();
    (_wanted[kind] ??= {}).add(id);
    final c = _done[key] = Completer<void>();
    if (!_scheduled) {
      _scheduled = true;
      Future.microtask(_fetchWanted);
    }
    return c.future;
  }

  Future<void> _fetchWanted() async {
    _scheduled = false;
    final wanted = {
      for (final MapEntry(:key, :value) in _wanted.entries) key: {...value},
    };
    _wanted.clear();
    final keys = {
      for (final MapEntry(:key, :value) in wanted.entries)
        for (final id in value) (key, id),
    };
    String name((WorldKind?, String) k) => '${k.$1?.name}:${k.$2}';
    try {
      final part = await _repo.fetch(state, wanted);
      state = _merge(part);
      for (final k in keys) {
        final (kind, id) = k;
        final found = kind == null
            ? WorldKind.values.any((w) => state.has(w, id))
            : state.has(kind, id);
        if (!found) _missing.add(name(k));
      }
    } catch (e) {
      debugPrint('Loading failed: $e');
      // Try again next time someone asks.
      _asked.removeAll(keys.map(name));
    } finally {
      for (final k in keys) {
        _done.remove(name(k))?.complete();
      }
    }
  }

  final _paging = <WorldKind>{};

  /// Posts deleted on this phone. A fetch that started before the delete
  /// reached the server could still bring one back; this keeps it out.
  final _deleted = <String>{};

  /// Whether this phone deleted post [id].
  bool wasDeleted(String id) => _deleted.contains(id);

  World _merge(World part) => state.merge(
    _deleted.isEmpty
        ? part
        : World(
            people: part.people,
            orgs: part.orgs,
            projects: part.projects,
            opportunities: part.opportunities,
            events: part.events,
            posts: [
              for (final p in part.posts)
                if (!_deleted.contains(p.id)) p,
            ],
            reviews: part.reviews,
            following: part.following,
            privateRoles: part.privateRoles,
            closedRoles: part.closedRoles,
            live: part.live,
            pages: part.pages,
            complete: part.complete,
          ),
  );

  /// A post its author deleted.
  void removePost(String id) {
    _deleted.add(id);
    // Asked for again (it's open on screen), it's gone, not loading.
    _missing.add('${WorldKind.posts.name}:$id');
    state = _withoutPost(id);
  }

  World _withoutPost(String id) => World(
    people: state.people,
    orgs: state.orgs,
    projects: state.projects,
    opportunities: state.opportunities,
    events: state.events,
    posts: [
      for (final p in state.posts)
        if (p.id != id) p,
    ],
    reviews: state.reviews,
    following: state.following,
    privateRoles: state.privateRoles,
    closedRoles: state.closedRoles,
    live: state.live,
    pages: state.pages,
    complete: state.complete,
  );

  /// The next page of [kind], for a list scrolled to its end.
  Future<void> more(WorldKind kind) async {
    if (!state.live || state.complete.contains(kind) || !_paging.add(kind)) {
      return;
    }
    try {
      state = _merge(await _repo.page(state, kind));
    } catch (e) {
      debugPrint('Loading more failed: $e');
    } finally {
      _paging.remove(kind);
    }
  }

  /// Search results from the server, added so lists can show them.
  Future<void> search(String q) async {
    if (!state.live || q.trim().length < 2) return;
    try {
      state = _merge(await _repo.search(state, q.trim()));
    } catch (e) {
      debugPrint('Search failed: $e');
    }
  }
}

final worldProvider = NotifierProvider<WorldNotifier, World>(WorldNotifier.new);

/// Reads the world from Supabase as the signed-in person: the access rules
/// decide what's in it (shared projects, open roles, their own and their
/// houses' private ones).
class WorldRepository {
  SupabaseClient get _db => Supabase.instance.client;

  static const _peopleColumns =
      'id, name, headline, craft, city, years_active, languages, verified, '
      'available_from, open_to_work, gear, is_private, photo_path, created_at, '
      'experience, open_to_travel';
  static const _houseColumns =
      'id, name, city, about, verification, logo_path, website';
  static const _projectColumns =
      'id, title, public_title, year, format, stage, logline, poster_path, '
      'stills, owner_id, shared, release_date, updated_at, '
      'project_houses(house_id, is_lead)';
  static const _eventColumns =
      'id, type, title, host_person_id, host_house_id, city, venue, '
      'online, link, starts_at, ends_at, summary, cover_path, project_id, '
      'speaker_ids, audience, capacity, closed, cancelled, changed, '
      'interested_count';

  /// A page of each list; the first load takes one of each. Settable at
  /// build time (`--dart-define=PAGE_SIZE=5`) to try paging on little data.
  static const pageSize = int.fromEnvironment('PAGE_SIZE', defaultValue: 40);

  /// `in` filters are kept short.
  static const _chunk = 100;

  Future<List<Map<String, dynamic>>> _byIds(
    String table,
    String columns,
    Iterable<String> ids, {
    String column = 'id',
  }) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return const [];
    final parts = await Future.wait([
      for (var i = 0; i < list.length; i += _chunk)
        _db
            .from(table)
            .select(columns)
            .inFilter(
              column,
              list.sublist(
                i,
                i + _chunk > list.length ? list.length : i + _chunk,
              ),
            ),
    ]);
    return [for (final p in parts) ...p];
  }

  static String _now() => DateTime.now().toUtc().toIso8601String();

  /// The first page for [personId]: recent posts, open roles, upcoming
  /// events and shared projects, their own and their houses' things,
  /// who they follow and people in their city, and everything those refer
  /// to.
  Future<World> load(String personId) async {
    final [me, follows, memberships] = await Future.wait([
      _db.from('people').select(_peopleColumns).eq('id', personId),
      _db
          .from('follows')
          .select('person_id, house_id')
          .eq('follower_id', personId),
      _db.from('house_members').select('house_id').eq('person_id', personId),
    ]);
    final city = me.firstOrNull?['city'] as String? ?? '';
    final myHouses = [for (final m in memberships) m['house_id'] as String];
    final mine = [
      'author_id.eq.$personId',
      if (myHouses.isNotEmpty) 'house_id.in.(${myHouses.join(',')})',
    ].join(',');

    final [
      roles,
      myRoles,
      events,
      myEvents,
      posts,
      projects,
      ownProjects,
      houseProjectIds,
      nearby,
    ] = await Future.wait([
      _db
          .from('roles')
          .select()
          .eq('status', 'open')
          .eq('visibility', 'open')
          .order('created_at', ascending: false)
          .limit(pageSize),
      // Their own and their houses' roles, closed and private included.
      _db.from('roles').select().or(mine),
      _db
          .from('events')
          .select(_eventColumns)
          .gte('ends_at', _now())
          .order('starts_at', ascending: true)
          .limit(pageSize),
      _db
          .from('events')
          .select(_eventColumns)
          .or(
            [
              'host_person_id.eq.$personId',
              if (myHouses.isNotEmpty)
                'host_house_id.in.(${myHouses.join(',')})',
              'speaker_ids.cs.{$personId}',
            ].join(','),
          ),
      _db
          .from('posts')
          .select()
          .order('created_at', ascending: false)
          .limit(pageSize),
      _db
          .from('projects')
          .select(_projectColumns)
          .eq('shared', true)
          .order('updated_at', ascending: false)
          .limit(pageSize),
      _db.from('projects').select(_projectColumns).eq('owner_id', personId),
      _byIds('project_houses', 'project_id', myHouses, column: 'house_id'),
      city.isEmpty
          ? Future.value(const <Map<String, dynamic>>[])
          // Not themselves, people they follow ("People near you" is for
          // finding new people) or anyone hidden from search.
          : _listPeople(near: city),
    ]);
    final houseProjects = await _byIds('projects', _projectColumns, {
      for (final r in houseProjectIds) r['project_id'] as String,
    });

    final part = await _complete(
      const World(
        people: [],
        orgs: [],
        projects: [],
        opportunities: [],
        events: [],
        posts: [],
        reviews: {},
        following: {},
        live: true,
      ),
      people: [...me, ...nearby],
      projects: [...projects, ...ownProjects, ...houseProjects],
      roles: [...roles, ...myRoles],
      events: [...events, ...myEvents],
      posts: posts,
      morePeople: {
        for (final f in follows)
          if (f['person_id'] case final String id) id,
      },
      moreHouses: {
        ...myHouses,
        for (final f in follows)
          if (f['house_id'] case final String id) id,
      },
    );
    return World(
      people: part.people,
      orgs: part.orgs,
      projects: part.projects,
      opportunities: part.opportunities,
      events: part.events,
      posts: part.posts,
      reviews: part.reviews,
      following: {
        for (final f in follows) ?(f['person_id'] ?? f['house_id']) as String?,
      },
      privateRoles: part.privateRoles,
      closedRoles: part.closedRoles,
      live: true,
      listed: {for (final p in nearby) p['id'] as String},
      pages: {
        WorldKind.roles: pageSize,
        WorldKind.events: pageSize,
        WorldKind.posts: pageSize,
        WorldKind.projects: pageSize,
      },
      complete: {
        if (roles.length < pageSize) WorldKind.roles,
        if (events.length < pageSize) WorldKind.events,
        if (posts.length < pageSize) WorldKind.posts,
        if (projects.length < pageSize) WorldKind.projects,
      },
    );
  }

  /// [wanted] ids by kind (null: not sure which), and what they refer to.
  Future<World> fetch(World have, Map<WorldKind?, Set<String>> wanted) async {
    Set<String> of(WorldKind kind) => {...?wanted[kind], ...?wanted[null]};
    final [people, houses, projects, roles, events, posts] = await Future.wait([
      _byIds('people', _peopleColumns, of(WorldKind.people)),
      _byIds('houses', _houseColumns, of(WorldKind.houses)),
      _byIds('projects', _projectColumns, of(WorldKind.projects)),
      _byIds('roles', '*', of(WorldKind.roles)),
      _byIds('events', _eventColumns, of(WorldKind.events)),
      _byIds('posts', '*', of(WorldKind.posts)),
    ]);
    return _complete(
      have,
      people: people,
      houses: houses,
      projects: projects,
      roles: roles,
      events: events,
      posts: posts,
    );
  }

  /// The next page of [kind].
  Future<World> page(World have, WorldKind kind) async {
    final from = have.pages[kind] ?? 0;
    final to = from + pageSize - 1;
    final rows = await switch (kind) {
      WorldKind.people => _listPeople(skip: from),
      WorldKind.houses =>
        _db.from('houses').select(_houseColumns).order('name').range(from, to),
      WorldKind.projects =>
        _db
            .from('projects')
            .select(_projectColumns)
            .eq('shared', true)
            .order('updated_at', ascending: false)
            .range(from, to),
      WorldKind.roles =>
        _db
            .from('roles')
            .select()
            .eq('status', 'open')
            .eq('visibility', 'open')
            .order('created_at', ascending: false)
            .range(from, to),
      WorldKind.events =>
        _db
            .from('events')
            .select(_eventColumns)
            .gte('ends_at', _now())
            .order('starts_at', ascending: true)
            .range(from, to),
      WorldKind.posts =>
        _db
            .from('posts')
            .select()
            .order('created_at', ascending: false)
            .range(from, to),
    };
    final part = await _complete(
      have,
      people: kind == WorldKind.people ? rows : const [],
      houses: kind == WorldKind.houses ? rows : const [],
      projects: kind == WorldKind.projects ? rows : const [],
      roles: kind == WorldKind.roles ? rows : const [],
      events: kind == WorldKind.events ? rows : const [],
      posts: kind == WorldKind.posts ? rows : const [],
    );
    return part.merge(
      World(
        people: const [],
        orgs: const [],
        projects: const [],
        opportunities: const [],
        events: const [],
        posts: const [],
        reviews: const {},
        following: const {},
        live: true,
        listed: {
          if (kind == WorldKind.people)
            for (final r in rows) r['id'] as String,
        },
        pages: {kind: from + rows.length},
        complete: {if (rows.length < pageSize) kind},
      ),
    );
  }

  /// People, roles, projects and houses matching [q], from the server's
  /// search (which reaches everyone, not just what's loaded).
  Future<World> search(World have, String q) async {
    final params = {'q': q, 'max_results': 20};
    final [people, roles, projects, houses] = await Future.wait([
      _db.rpc<List<dynamic>>('search_people', params: params),
      _db.rpc<List<dynamic>>('search_roles', params: params),
      _db.rpc<List<dynamic>>('search_projects', params: params),
      _db.rpc<List<dynamic>>('search_houses', params: params),
    ]);
    List<Map<String, dynamic>> rows(List<dynamic> l) => [
      for (final r in l) (r as Map).cast<String, dynamic>(),
    ];
    // Search gives people's public card; the rest of the row comes by id.
    return _complete(
      have,
      roles: rows(roles),
      houses: rows(houses),
      morePeople: {for (final p in rows(people)) p['id'] as String},
      moreProjects: {for (final p in rows(projects)) p['id'] as String},
      listed: {for (final p in rows(people)) p['id'] as String},
    );
  }

  /// A page of people to list, newest first ([near]: in that city and not
  /// followed yet). The server leaves out the viewer, people who turned
  /// off "Show me in search" and people who blocked the viewer.
  Future<List<Map<String, dynamic>>> _listPeople({
    String? near,
    int skip = 0,
  }) async {
    final rows = await _db.rpc<List<dynamic>>(
      'discover_people',
      params: {'near': near, 'max_results': pageSize, 'skip': skip},
    );
    return [for (final r in rows) (r as Map).cast<String, dynamic>()];
  }

  /// Turns rows into a world, fetching what they refer to that [have]
  /// doesn't hold: projects named by roles and events, those projects'
  /// people and reviews, and the people and houses behind all of it.
  Future<World> _complete(
    World have, {
    List<Map<String, dynamic>> people = const [],
    List<Map<String, dynamic>> houses = const [],
    List<Map<String, dynamic>> projects = const [],
    List<Map<String, dynamic>> roles = const [],
    List<Map<String, dynamic>> events = const [],
    List<Map<String, dynamic>> posts = const [],
    Set<String> morePeople = const {},
    Set<String> moreHouses = const {},
    Set<String> moreProjects = const {},
    Set<String> listed = const {},
  }) async {
    // The first load asks for open roles and the viewer's own, which
    // overlap (likewise events and projects): each row once.
    List<Map<String, dynamic>> once(List<Map<String, dynamic>> rows) {
      final seen = <Object?>{};
      return [
        for (final r in rows)
          if (seen.add(r['id'])) r,
      ];
    }

    people = once(people);
    houses = once(houses);
    projects = once(projects);
    roles = once(roles);
    events = once(events);
    posts = once(posts);
    final haveProjects = {for (final p in have.projects) p.id};
    final haveIds = {
      for (final p in have.people) p.id,
      for (final o in have.orgs) o.id,
    };

    // Projects the roles and events belong to.
    final projectIds = {for (final p in projects) p['id'] as String};
    final referred = {
      ...moreProjects,
      for (final r in [...roles, ...events]) ?r['project_id'] as String?,
    }.difference({...projectIds, ...haveProjects});
    final allProjects = [
      ...projects,
      ...await _byIds('projects', _projectColumns, referred),
    ];
    final newProjectIds = [for (final p in allProjects) p['id'] as String];

    final [projectPeople, reviews] = await Future.wait([
      _byIds(
        'project_people',
        'project_id, person_id, working_role, department, credit_state',
        newProjectIds,
        column: 'project_id',
      ),
      _byIds(
        'reviews',
        'project_id, person_id, stars, body, spoiler, created_at',
        newProjectIds,
        column: 'project_id',
      ),
    ]);

    // The people and houses behind it all.
    final loadedPeople = {for (final p in people) p['id'] as String};
    final loadedHouses = {for (final h in houses) h['id'] as String};
    final personRefs = {
      ...morePeople,
      for (final p in posts) ?p['author_id'] as String?,
      for (final r in roles) ?r['author_id'] as String?,
      for (final e in events) ...[
        ?e['host_person_id'] as String?,
        for (final s in e['speaker_ids'] as List? ?? const []) '$s',
      ],
      for (final p in allProjects) ?p['owner_id'] as String?,
      for (final r in projectPeople) ?r['person_id'] as String?,
      for (final r in reviews) ?r['person_id'] as String?,
    }.difference({...haveIds, ...loadedPeople});
    final houseRefs = {
      ...moreHouses,
      for (final p in posts) ?p['author_house_id'] as String?,
      for (final r in roles) ?r['house_id'] as String?,
      for (final e in events) ?e['host_house_id'] as String?,
      for (final p in allProjects)
        for (final h in p['project_houses'] as List? ?? const [])
          (h as Map)['house_id'] as String,
    }.difference({...haveIds, ...loadedHouses});
    final [morePeopleRows, moreHouseRows] = await Future.wait([
      _byIds('people', _peopleColumns, personRefs),
      _byIds('houses', _houseColumns, houseRefs),
    ]);

    final credits = <String, List<Credit>>{};
    final added = <String, List<Credit>>{};
    for (final r in projectPeople) {
      if (r['person_id'] == null) continue;
      final c = Credit(
        r['person_id'] as String,
        r['working_role'] as String,
        r['department'] as String? ?? '',
      );
      final into = r['credit_state'] == 'accepted' ? credits : added;
      (into[r['project_id'] as String] ??= []).add(c);
    }
    final projectList = [
      for (final p in allProjects) _project(p, credits, added),
    ];
    final titles = {
      for (final p in have.projects) p.id: p,
      for (final p in projectList) p.id: p,
    };
    final reviewMap = <String, List<FilmReview>>{
      // A project fetched again replaces its reviews; one without any has none.
      for (final id in newProjectIds) id: [],
    };
    for (final r in reviews) {
      reviewMap[r['project_id'] as String]!.add(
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
      people: [
        for (final p in [...people, ...morePeopleRows]) _person(p),
      ],
      orgs: [
        for (final h in [...houses, ...moreHouseRows])
          Org(
            id: h['id'] as String,
            name: h['name'] as String,
            city: h['city'] as String? ?? '',
            about: h['about'] as String? ?? '',
            verified: h['verification'] == 'verified',
            logo: media(h['logo_path']),
            website: h['website'] as String? ?? '',
          ),
      ],
      projects: projectList,
      opportunities: [for (final r in roles) _role(r, titles)],
      events: [for (final e in events) _event(e)],
      posts: [for (final p in posts) _post(p)],
      reviews: reviewMap,
      following: const {},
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
      live: true,
      listed: listed,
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
      // No headline written: what they do, from their craft
      // ("Cinematographer"), so lines like "role · city" read whole.
      role: switch ((p['headline'] as String? ?? '').trim()) {
        '' =>
          craftCatalog.where((c) => c.id == p['craft']).firstOrNull?.person ??
              '',
        final headline => headline,
      },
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
      experience: p['experience'] as String?,
      openToTravel: p['open_to_travel'] as bool? ?? false,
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
      working: p['title'] as String?,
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
