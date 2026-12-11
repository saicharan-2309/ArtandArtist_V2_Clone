import '../../core/config/env.dart';
import '../../data/sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalog.dart';
import '../../data/world.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../data/sample_data.dart';

/// The chips across the top of Discover.
enum DiscoverView {
  all('All', 'Search people, projects, events', 'crafts/stack'),
  posts('Posts', 'Search people, projects, events', 'crafts/print'),
  people('People', 'Search people and production houses', 'tiles/people'),
  opportunities(
    'Opportunities',
    'Search roles, casting and collaborations',
    'tiles/crews',
  ),
  projects('Projects', 'Search projects and productions', 'tiles/projects'),
  events('Events', 'Search events', 'tiles/events'),
  reviews('Reviews', 'Search films', 'tiles/reviews');

  const DiscoverView(this.label, this.placeholder, this.icon);
  final String label;
  final String placeholder;
  final String icon;
}

class _ViewNotifier extends Notifier<DiscoverView> {
  @override
  DiscoverView build() => DiscoverView.all;
  void set(DiscoverView v) => state = v;
}

final discoverViewProvider = NotifierProvider<_ViewNotifier, DiscoverView>(
  _ViewNotifier.new,
);

class _QueryNotifier extends Notifier<String> {
  @override
  String build() => '';
  void set(String q) => state = q;
}

final discoverQueryProvider = NotifierProvider<_QueryNotifier, String>(
  _QueryNotifier.new,
);

/// Selected filter facets, keyed per view (e.g. `people.craft`). A missing
/// key means "any".
class DiscoverFacets extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};

  void set(String key, String? value) {
    final next = {...state};
    value == null ? next.remove(key) : next[key] = value;
    state = next;
  }

  void toggle(String key) => set(key, state.containsKey(key) ? null : 'on');
}

final discoverFacetsProvider =
    NotifierProvider<DiscoverFacets, Map<String, String>>(DiscoverFacets.new);

/// People the viewer follows; starts from the world's follow list.
class Following extends Notifier<Set<String>> {
  @override
  Set<String> build() => {...ref.watch(worldProvider).following};

  void toggle(String id) {
    final on = !state.contains(id);
    state = on ? {...state, id} : ({...state}..remove(id));
    ref.read(dbSyncProvider).follow(id, on);
  }
}

final followingProvider = NotifierProvider<Following, Set<String>>(
  Following.new,
);

/// Human-readable craft names used by the craft filters.
const craftLabels = <String, String>{
  'cinematographer': 'Cinematography',
  'camera': 'Camera crew',
  'lighting': 'Lighting',
  'director': 'Direction',
  'editor': 'Editing',
  'colourist': 'Colour',
  'sound': 'Sound',
  'production': 'Production',
  'production-design': 'Production design',
  'costume': 'Costume',
  'actor': 'Acting',
  'writing': 'Writing',
  'music': 'Music',
  'vfx': 'VFX & animation',
  'makeup': 'Make-up & hair',
};

/// Crafts by family, as the craft pickers group them (`mk`).
const craftGroups = <(String, List<String>)>[
  ('Direction and writing', ['director', 'writing']),
  ('Acting', ['actor']),
  ('Camera and lighting', ['cinematographer', 'camera', 'lighting']),
  ('Post and sound', ['editor', 'colourist', 'vfx', 'sound', 'music']),
  ('Art, costume and make-up', ['production-design', 'costume', 'makeup']),
  ('Production', ['production']),
];

/// Experience bands in "Filter people" (`vk`).
const experienceBands = <String, String>{
  'any': 'Any',
  'starting': 'Under 3 years',
  'mid': '3 to 10 years',
  'senior': '10+ years',
};

/// Languages in "Works in" (`N9`).
const workLanguages = [
  'Telugu',
  'Hindi',
  'Tamil',
  'Malayalam',
  'Kannada',
  'Marathi',
  'Bengali',
  'English',
];

/// Project stages in the Projects filter (`yk`).
const projectStages = <String, String>{
  'live': 'Being made now',
  'hiring': 'Hiring',
  'released': 'Released',
  'week': 'Out this week',
  'top': 'Top rated',
};

extension EventKindLabel on EventType {
  /// Long labels used on Discover's event tickets.
  String get kindLabel => kind;
}

/// How well a person fits a role: their craft is asked for (3), or is in
/// the same family (2).
int _fit(Person p, Opportunity r) {
  final crafts = [p.craft];
  if (r.forCrafts.any(crafts.contains)) return 3;
  for (final (_, family) in craftGroups) {
    if (r.forCrafts.any(family.contains) && crafts.any(family.contains)) {
      return 2;
    }
  }
  return 0;
}

/// People ranked for a house's roles (`sv`): best fit, then in the
/// house's city, then open to work, then verified credits. With [roles]
/// given, only people who fit one of them stay.
List<(Person, Opportunity?)> rankForRoles(
  Catalog c,
  Iterable<Person> people,
  List<Opportunity> roles,
  String city,
) {
  final ranked = [
    for (final p in people)
      () {
        Opportunity? best;
        var fit = 0;
        for (final r in [...roles]..sort((a, b) => a.id.compareTo(b.id))) {
          final f = _fit(p, r);
          if (f > fit) (best, fit) = (r, f);
        }
        return (p, best, fit);
      }(),
  ].where((e) => roles.isEmpty || e.$3 > 0).toList();
  int b(bool v) => v ? 1 : 0;
  ranked.sort(
    (x, y) => switch (y.$3 - x.$3) {
      0 => switch (b(y.$1.city == city) - b(x.$1.city == city)) {
        0 => switch (b(y.$1.isAvailable) - b(x.$1.isAvailable)) {
          0 => switch (c.verifiedCredits(y.$1.id) -
              c.verifiedCredits(x.$1.id)) {
            0 => x.$1.id.compareTo(y.$1.id),
            final d => d,
          },
          final d => d,
        },
        final d => d,
      },
      final d => d,
    },
  );
  return [for (final e in ranked) (e.$1, e.$2)];
}

/// Lists shown on Discover, already filtered by search and facets.
class DiscoverData {
  DiscoverData(
    this.c,
    this.query,
    this.facets, {
    this.houseRoles = const [],
    this.houseCity,
    this.hiddenRoles = const {},
  });

  final Catalog c;

  /// Closed roles and roles kept to a house: not listed.
  final Set<String> hiddenRoles;

  /// The prototype's order for the sample items, with anything else (new,
  /// or from the database) first, newest first. Items no longer there are
  /// left out.
  static List<T> _ordered<T>(
    List<T> all,
    List<String> order,
    String Function(T) id,
  ) {
    final byId = {for (final x in all) id(x): x};
    final known = order.toSet();
    return [
      for (final x in all)
        if (!known.contains(id(x))) x,
      for (final i in order) ?byId[i],
    ];
  }

  final String query;
  final Map<String, String> facets;

  /// Acting as a house: its open roles and city. People are ranked for
  /// those roles and can be narrowed to one ("For role").
  final List<Opportunity> houseRoles;
  final String? houseCity;

  bool get forHouse => houseCity != null;

  /// The role each person is shown "For", acting as a house.
  late final Map<String, Opportunity> matchedRoles = {
    for (final (p, r) in _ranked) p.id: ?r,
  };

  bool _match(Iterable<String?> fields) {
    if (query.trim().isEmpty) return true;
    final q = query.trim().toLowerCase();
    return fields.any((f) => f != null && f.toLowerCase().contains(q));
  }

  // People -------------------------------------------------------------------
  List<Person> get allPeople =>
      c.people.where((p) => p.id != Sample.viewerId && !p.isPrivate).toList();

  List<Person> get people =>
      forHouse ? [for (final (p, _) in _ranked) p] : _filteredPeople;

  late final List<(Person, Opportunity?)> _ranked = forHouse
      ? rankForRoles(c, _filteredPeople, switch (facets['people.role']) {
          null => const <Opportunity>[],
          'our-roles' => houseRoles,
          final id => houseRoles.where((r) => r.id == id).toList(),
        }, houseCity!)
      : const [];

  /// People to discover: not those the viewer already follows (which
  /// includes connections). Someone who follows the viewer still shows
  /// until the viewer follows back. Searching finds everyone, and a house
  /// looking for crew sees everyone. Follows are as loaded, so a card
  /// doesn't vanish the moment Follow is tapped.
  List<Person> get _filteredPeople => allPeople
      .where((p) => forHouse || query.trim().isNotEmpty || !c.follows(p.id))
      .where(
        (p) =>
            facets['people.craft'] == null || p.craft == facets['people.craft'],
      )
      .where((p) => facets['people.open'] == null || p.isAvailable)
      .where((p) => facets['people.near'] == null || p.city == c.viewer.city)
      .where(
        (p) => facets['people.verified'] == null || c.verifiedCredits(p.id) > 0,
      )
      // Only the viewer sets "open to travel" in the prototype.
      .where((p) => facets['people.travel'] == null)
      .where(
        (p) => switch (facets['people.exp']) {
          'starting' => p.years < 3,
          'mid' => p.years >= 3 && p.years <= 10,
          'senior' => p.years > 10,
          _ => true,
        },
      )
      .where(
        (p) =>
            facets['people.lang'] == null ||
            p.languages.contains(facets['people.lang']),
      )
      .where((p) => _match([p.name, p.role, p.city]))
      .toList();

  /// Production houses, when People is switched to houses.
  List<Org> get houses => c.orgs
      .where((o) => o.verified)
      .where((o) => facets['people.near'] == null || o.city == c.viewer.city)
      .where((o) => _match([o.name, o.city, o.about]))
      .toList();

  // Posts --------------------------------------------------------------------
  // Masonry columns in the prototype's order, and the tint of each text post.
  static const _postColumns = [
    [
      'p-meera-note',
      'p-sameer-portrait',
      'p5',
      'p-vikram-video',
      'p6',
      'p7',
      'p16',
      'p-tara-portrait',
      'p8',
      'p11',
      'p13',
    ],
    [
      'p-devika-note',
      'p1',
      'p-ishaan-square',
      'p3',
      'p2',
      'p10',
      'p15',
      'p-kabir-note',
      'p4',
      'p9',
      'p12',
      'p14',
    ],
  ];
  static const textPanels = {
    'p-meera-note': 3,
    'p13': 3,
    'p-devika-note': 1,
    'p2': 1,
    'p-kabir-note': 2,
  };

  Post post(String id) => c.posts.firstWhere((p) => p.id == id);

  /// Posts the prototype doesn't place: new ones, newest first.
  List<Post> get _newPosts {
    final known = {for (final col in _postColumns) ...col};
    return [
      for (final p in c.posts)
        if (!known.contains(p.id)) p,
    ];
  }

  bool _postVisible(Post p) {
    final craft = facets['posts.craft'];
    return (craft == null || c.person(p.authorId).craft == craft) &&
        _match([p.text, c.person(p.authorId).name, p.project]);
  }

  List<List<Post>> get postColumns {
    final byId = {for (final p in c.posts) p.id: p};
    final fresh = _newPosts;
    return [
      for (final (i, col) in _postColumns.indexed)
        [
          // New posts alternate across the two columns, at the top.
          for (final (j, p) in fresh.indexed)
            if (j % 2 == i) p,
          for (final id in col) ?byId[id],
        ].where(_postVisible).toList(),
    ];
  }

  /// The "All" rail: the first eight posts, kabir's note aside.
  List<Post> get postRail => [
    ..._newPosts,
    for (final id in [
      'p-meera-note',
      'p-devika-note',
      'p1',
      'p-sameer-portrait',
      'p-ishaan-square',
      'p5',
      'p3',
      'p-vikram-video',
    ])
      ?c.posts.where((p) => p.id == id).firstOrNull,
  ].where(_postVisible).take(8).toList();

  // Opportunities --------------------------------------------------------------
  static const _opportunityOrder = [
    'o-neela-dop',
    'o-neela-journalist',
    'o-backwaters',
    'o-quiet-hours',
    'o-faultlines-2u',
    'o-chai-ad',
    'o-mv-arjun',
    'o-paperboats-lead',
    'o-devika-short',
    'o-northstar-mother',
    'o-gaffer-arjun',
    'o-faultlines-editor',
    'o-faultlines-colour',
    'o-faultlines-vfx',
    'o-faultlines-coordinator',
    'o-homeloan-director',
    'o-homeloan-design',
    'o-quiet-sound',
    'o-saltwater-writer',
  ];

  List<Opportunity> get opportunities =>
      _ordered(c.opportunities, _opportunityOrder, (o) => o.id)
          .where((o) => !hiddenRoles.contains(o.id))
          // Past their closing date: no longer open (as on Home).
          .where((o) => o.closesInDays == null || o.closesInDays! >= 0)
          .where(
            (o) =>
                facets['opps.type'] == null ||
                o.kind.name == facets['opps.type'],
          )
          .where(
            (o) =>
                facets['opps.mine'] == null ||
                o.forCrafts.contains(c.viewer.craft),
          )
          .where((o) => facets['opps.paid'] == null || o.paid)
          .where((o) => facets['opps.verified'] == null || o.orgId != null)
          .where(
            (o) =>
                facets['opps.travel'] == null ||
                RegExp(
                  'travel',
                  caseSensitive: false,
                ).hasMatch('${o.distance ?? ''} ${o.about}'),
          )
          .where(
            (o) =>
                facets['opps.near'] == null || o.city.contains(c.viewer.city),
          )
          .where(
            (o) => _match([
              o.role,
              o.project,
              c.ownerName(o.orgId ?? o.authorId!),
              o.city,
            ]),
          )
          .toList();

  // Projects -----------------------------------------------------------------
  static const _projectOrder = [
    'neela',
    'neeliraat',
    'monsoon',
    'backwaters',
    'kaaval',
    'faultlines',
    'dhoop',
    'ratri',
    'salt',
    'chairain',
    'tworooms',
  ];

  List<Project> get projects {
    final stage = facets['projects.stage'];
    final list = _ordered(c.projects, _projectOrder, (p) => p.id)
        // Projects not shared yet stay off Discover.
        .where((p) => p.shared || _projectOrder.contains(p.id))
        .where(
          (p) => switch (stage) {
            'live' => !p.isReleased,
            'released' => p.isReleased,
            'hiring' => c.hiringCount(p) > 0,
            'week' => _fresh(p),
            _ => true,
          },
        )
        .where((p) => _match([p.title, c.projectOwnerName(p), p.format]))
        .toList();
    if (stage == 'top') {
      list
        ..removeWhere((p) => c.reviews(p.id).isEmpty)
        ..sort((a, b) => c.rating(b.id).compareTo(c.rating(a.id)));
    }
    return list;
  }

  // Events -------------------------------------------------------------------
  List<AppEvent> get events {
    final now = Sample.now;
    final when = facets['events.when'];
    return (c.events.where((e) => !e.cancelled && e.start.isAfter(now)).toList()
          ..sort((a, b) => a.start.compareTo(b.start)))
        .where(
          (e) =>
              facets['events.city'] == null || e.city == facets['events.city'],
        )
        .where(
          (e) =>
              facets['events.type'] == null ||
              e.type.name == facets['events.type'],
        )
        .where(
          (e) => switch (when) {
            'week' => e.start.difference(now).inDays < 7,
            'month' => e.start.difference(now).inDays < 31,
            _ => true,
          },
        )
        .where((e) => _match([e.title, e.city, c.ownerName(e.hostId), e.venue]))
        .toList();
  }

  // Reviews ------------------------------------------------------------------
  /// The sample films out this week (sample mode has no real dates).
  static const outThisWeek = ['dhoop', 'ratri'];
  static const _quoteBy = {'dhoop': 'vikram', 'ratri': 'meera'};

  /// Out this week: released in the last seven days or opening in the next
  /// seven (and the sample's two films).
  bool _fresh(Project p) {
    if (outThisWeek.contains(p.id)) return true;
    final d = p.releaseDate;
    if (d == null) return false;
    final days = d.difference(Sample.now).inHours / 24;
    return days > -7 && days <= 7;
  }

  List<Project> get freshFilms =>
      (c.projects.where((p) => p.shared && _fresh(p)).toList()..sort(
            (a, b) => (a.releaseDate ?? Sample.now).compareTo(
              b.releaseDate ?? Sample.now,
            ),
          ))
          .where((p) => _match([p.title]))
          .toList();

  /// The review a fresh film's card quotes: the sample's chosen one, or the
  /// best written one without spoilers; null when there's none yet.
  FilmReview? quoteFor(String projectId) {
    final reviews = c.reviews(projectId);
    final chosen = reviews
        .where((r) => r.personId == _quoteBy[projectId])
        .firstOrNull;
    if (chosen != null) return chosen;
    final written = [
      for (final r in reviews)
        if (r.text.isNotEmpty && !r.spoiler) r,
    ]..sort((a, b) => b.stars.compareTo(a.stars));
    return written.firstOrNull;
  }

  List<Project> get topRated =>
      (c.projects
              .where(
                (p) => p.isReleased && c.reviews(p.id).isNotEmpty && !_fresh(p),
              )
              .toList()
            ..sort((a, b) => c.rating(b.id).compareTo(c.rating(a.id))))
          .where((p) => _match([p.title]))
          .toList();

  /// Latest written reviews of this week's films, newest first.
  List<(Project, FilmReview)> get recentReviews {
    final all =
        [
          for (final p in freshFilms)
            for (final r in c.reviews(p.id))
              if (r.text.isNotEmpty && r.personId != Sample.viewerId) (p, r),
        ]..sort(
          // Real reviews count hours since written; the sample's, hours
          // after the film came out.
          (a, b) => Env.clerkConfigured
              ? a.$2.hoursAgo.compareTo(b.$2.hoursAgo)
              : b.$2.hoursAgo.compareTo(a.$2.hoursAgo),
        );
    return all
        .where(
          (e) => _match([e.$1.title, c.person(e.$2.personId).name, e.$2.text]),
        )
        .take(8)
        .toList();
  }

  /// Age label of a review, as the prototype shows it ("10h", "2d").
  /// Sample reviews are timed in hours after the film's release.
  static String reviewAge(FilmReview r, DateTime? release) {
    // Real reviews know how long ago they were written.
    final since = Env.clerkConfigured
        ? r.hoursAgo
        : (release == null ? 82 : Sample.now.difference(release).inHours) -
              r.hoursAgo;
    final h = since.clamp(1, 1 << 30);
    return h < 24 ? '${h}h' : '${(h / 24).round()}d';
  }
}

final discoverDataProvider = Provider<DiscoverData>((ref) {
  final c = ref.watch(catalogProvider);
  final acting = ref.watch(actingProvider);
  final closed = ref.watch(closedRolesProvider);
  final private = ref.watch(privateRolesProvider);
  if (acting == 'self') {
    return DiscoverData(
      c,
      ref.watch(discoverQueryProvider),
      ref.watch(discoverFacetsProvider),
      hiddenRoles: {...closed.keys, ...private},
    );
  }
  return DiscoverData(
    c,
    ref.watch(discoverQueryProvider),
    ref.watch(discoverFacetsProvider),
    houseRoles: c.opportunities
        .where(
          (o) =>
              o.orgId == acting &&
              !closed.containsKey(o.id) &&
              !private.contains(o.id) &&
              (o.closesInDays == null || o.closesInDays! >= 0),
        )
        .toList(),
    houseCity: c.org(acting).city,
  );
});
