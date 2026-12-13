import '../features/inbox/inbox_data.dart' show blockedProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/widgets/app_photo.dart';
import 'activity.dart';
import 'events.dart';
import 'house.dart';
import 'models.dart';
import 'sample_data.dart';
import 'user_content.dart';
import 'world.dart';

/// The viewer's edited person (name, city, photo …), set by the profile
/// editor; null until they change something.
class ViewerEdit extends Notifier<Person?> {
  @override
  Person? build() => null;
  void set(Person p) => state = p;
}

final viewerEditProvider = NotifierProvider<ViewerEdit, Person?>(
  ViewerEdit.new,
);

/// Read access to people, orgs, projects, opportunities and events, over
/// the [World] (the sample, or the database once signed in) plus what the
/// viewer created and edited on this device.
class Catalog {
  Catalog([
    World? world,
    this.mine = const UserContent(),
    Person? viewerEdit,
    this.roleEdits = const {},
    this.myReviews = const {},
    this.eventEdits = const {},
    Map<String, ProjectEdit> projectEdits = const {},
    this.onMiss,
    this.blocked = const {},
    Map<String, Org> orgEdits = const {},
  ]) : world = world ?? World.sample(),
       _projectEdits = projectEdits,
       _people = {
         for (final p in (world ?? World.sample()).people)
           p.id: p.id == viewerEdit?.id ? viewerEdit! : p,
       },
       _orgs = {
         for (final o in [...(world ?? World.sample()).orgs, ...mine.orgs])
           o.id: orgEdits[o.id] ?? o,
       },
       _projects = {
         for (final p in [
           ...mine.projects,
           ...(world ?? World.sample()).projects,
         ])
           p.id: projectEdits[p.id]?.applyTo(p) ?? p,
       };

  /// The shared data underneath.
  final World world;

  /// People the viewer blocked: their posts, roles, events and profiles
  /// aren't listed. Looked up by id (a thread, a credit) they still show.
  final Set<String> blocked;

  /// Told when something asked for isn't loaded, so it can be fetched.
  /// Until then a stand-in is shown.
  final void Function(WorldKind kind, String id)? onMiss;

  /// What the viewer created on this device, listed ahead of the samples.
  final UserContent mine;

  /// A house's edits to its open roles (city, dates, about).
  final Map<String, RoleEdit> roleEdits;

  /// Reviews the viewer posted on this device; they replace any sample
  /// review of theirs and count towards a film's rating.
  final Map<String, FilmReview> myReviews;

  /// Organiser edits, closes and cancellations.
  final Map<String, AppEvent> eventEdits;

  /// House and owner edits to projects (title, logline, stage, sharing).
  final Map<String, ProjectEdit> _projectEdits;

  /// Roles name their project by title; a retitled project takes its
  /// roles with it.
  late final Map<String, String> _renamed = {
    for (final p in [...mine.projects, ...world.projects])
      if (_projectEdits[p.id]?.title case final t? when t != p.title)
        p.title: t,
  };

  final Map<String, Person> _people;
  final Map<String, Org> _orgs;
  final Map<String, Project> _projects;

  Person get viewer => person(Sample.viewerId);

  /// Someone the viewer can't see (a private profile, a deleted account)
  /// still appears where their name belongs: on a film's credits, in a
  /// thread. They aren't listed or linked anywhere else.
  Person person(String id) =>
      _people[id] ??
      _miss(WorldKind.people, id) ??
      Person(
        id: id,
        name: 'Art and Artist member',
        role: '',
        craft: '',
        city: '',
        years: 0,
        isPrivate: true,
      );

  Org org(String id) =>
      _orgs[id] ??
      _miss(WorldKind.houses, id) ??
      Org(
        id: id,
        name: 'Production house',
        city: '',
        about: '',
        verified: false,
      );

  /// Whether [id] is someone the viewer can open.
  bool canSee(String id) => _people.containsKey(id) || _orgs.containsKey(id);
  Project project(String id) =>
      _projects[id] ??
      _miss(WorldKind.projects, id) ??
      Project(
        id: id,
        title: '',
        year: '',
        format: '',
        stage: '',
        media: const Media(''),
        poster: false,
      );

  /// Asks for [id] and gives null, so a stand-in follows.
  T? _miss<T>(WorldKind kind, String id) {
    onMiss?.call(kind, id);
    return null;
  }

  List<Person> get people => [
    for (final p in _people.values)
      if (!blocked.contains(p.id)) p,
  ];
  List<Org> get orgs => _orgs.values.toList();
  List<Project> get projects => [
    for (final p in _both(mine.projects, world.projects, (p) => p.id))
      _projects[p.id]!,
  ];
  List<Opportunity> get opportunities => [
    for (final o in _both(mine.opportunities, world.opportunities, (o) => o.id))
      if (!blocked.contains(o.authorId) || o.orgId != null)
        switch (roleEdits[o.id]) {
          null => o,
          final e => o.copyWith(city: e.city, dates: e.dates, about: e.about),
        }.copyWith(project: _renamed[o.project]),
  ];
  List<AppEvent> get events => [
    for (final e in _both(mine.events, world.events, (e) => e.id))
      if (!blocked.contains(e.hostId)) eventEdits[e.id] ?? e,
  ];
  List<Post> get posts => [
    for (final p in _both(mine.posts, world.posts, (p) => p.id))
      if (!blocked.contains(p.authorId)) p,
  ];

  Opportunity opportunity(String id) =>
      opportunities.where((o) => o.id == id).firstOrNull ??
      _miss(WorldKind.roles, id) ??
      Opportunity(
        id: id,
        kind: OpportunityKind.crew,
        role: '',
        project: '',
        projectType: '',
        city: '',
        dates: '',
        compensation: '',
        paid: false,
        stage: '',
        about: '',
        media: const Media(''),
        postedAgo: '',
      );
  AppEvent event(String id) =>
      events.where((e) => e.id == id).firstOrNull ??
      _miss(WorldKind.events, id) ??
      AppEvent(
        id: id,
        type: EventType.other,
        title: '',
        hostId: '',
        city: '',
        venue: '',
        start: DateTime.now(),
        summary: '',
        media: const Media(''),
        hasCover: false,
      );

  /// What the viewer made here, then the world's; something made here
  /// and since loaded from the database appears once.
  static List<T> _both<T>(List<T> mine, List<T> world, String Function(T) id) {
    final here = {for (final t in mine) id(t)};
    return [
      ...mine,
      for (final t in world)
        if (!here.contains(id(t))) t,
    ];
  }

  /// Whether [id] of [kind] is loaded.
  bool has(WorldKind kind, String id) => switch (kind) {
    WorldKind.people => _people.containsKey(id),
    WorldKind.houses => _orgs.containsKey(id),
    WorldKind.projects => _projects.containsKey(id),
    WorldKind.roles => opportunities.any((o) => o.id == id),
    WorldKind.events => events.any((e) => e.id == id),
    WorldKind.posts => posts.any((p) => p.id == id),
  };

  /// Who posted an opportunity or hosts an event: an org name or a person's name.
  String ownerName(String id) => _orgs[id]?.name ?? person(id).name;

  bool isOrg(String id) => _orgs.containsKey(id);

  List<FilmReview> reviews(String projectId) {
    final sample = world.reviews[projectId] ?? const <FilmReview>[];
    final mine = myReviews[projectId];
    if (mine == null) return sample;
    return [mine, ...sample.where((r) => r.personId != Sample.viewerId)];
  }

  /// Average rating rounded to one decimal, as shown on film cards ("★ 3.9").
  double rating(String projectId) {
    final r = reviews(projectId);
    return r.isEmpty
        ? 0
        : r.map((e) => e.stars).reduce((a, b) => a + b) / r.length;
  }

  FilmReview? viewerReview(String projectId) => reviews(
    projectId,
  ).where((r) => r.personId == Sample.viewerId).firstOrNull;

  bool follows(String personId) => world.following.contains(personId);

  /// Whether [personId] may be listed (Discover, "People near you", crew
  /// suggestions): not someone who turned off "Show me in search".
  bool listed(String personId) => world.listed?.contains(personId) ?? true;

  /// Projects a person holds a verified credit on.
  int verifiedCredits(String personId) => projects
      .where((p) => p.credits.any((c) => c.personId == personId))
      .length;

  /// Open roles on a project. Matches the prototype, which counts any
  /// opportunity whose project name starts with the title (so "Salt" also
  /// counts "Salt 2" and "Salt Water").
  int hiringCount(Project p) => opportunities
      .where((o) => o.project == p.title || o.project.startsWith('${p.title} '))
      .length;

  /// Owner shown under a project: its first production house, or the person
  /// who started it.
  String projectOwnerName(Project p) =>
      p.orgIds.isNotEmpty ? org(p.orgIds.first).name : person(p.ownerId!).name;

  bool projectOwnerVerified(Project p) => p.orgIds.isNotEmpty;
}

final catalogProvider = Provider<Catalog>(
  (ref) => Catalog(
    ref.watch(worldProvider),
    ref.watch(userContentProvider),
    ref.watch(viewerEditProvider),
    ref.watch(roleEditsProvider),
    ref.watch(myReviewsProvider),
    ref.watch(eventEditsProvider),
    ref.watch(projectEditsProvider),
    ref.read(worldProvider.notifier).want,
    ref.watch(blockedProvider),
    ref.watch(houseEditsProvider),
  ),
);
