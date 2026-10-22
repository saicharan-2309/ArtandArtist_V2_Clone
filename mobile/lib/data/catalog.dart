import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'activity.dart';
import 'events.dart';
import 'house.dart';
import 'models.dart';
import 'sample_data.dart';
import 'user_content.dart';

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

/// Read access to people, orgs, projects, opportunities and events.
/// Backed by [Sample] for now; the same interface will sit over Supabase.
class Catalog {
  Catalog([
    this.mine = const UserContent(),
    Person? viewerEdit,
    this.roleEdits = const {},
    this.myReviews = const {},
    this.eventEdits = const {},
    Map<String, ProjectEdit> projectEdits = const {},
  ]) : _projectEdits = projectEdits,
       _people = {
         for (final p in Sample.people)
           p.id: p.id == viewerEdit?.id ? viewerEdit! : p,
       },
       _orgs = {
         for (final o in [...Sample.orgs, ...mine.orgs]) o.id: o,
       },
       _projects = {
         for (final p in [...mine.projects, ...Sample.projects])
           p.id: projectEdits[p.id]?.applyTo(p) ?? p,
       };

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
    for (final p in [...mine.projects, ...Sample.projects])
      if (_projectEdits[p.id]?.title case final t? when t != p.title)
        p.title: t,
  };

  final Map<String, Person> _people;
  final Map<String, Org> _orgs;
  final Map<String, Project> _projects;

  Person get viewer => person(Sample.viewerId);
  Person person(String id) => _people[id]!;
  Org org(String id) => _orgs[id]!;
  Project project(String id) => _projects[id]!;

  List<Person> get people => _people.values.toList();
  List<Org> get orgs => _orgs.values.toList();
  List<Project> get projects => [
    for (final p in [...mine.projects, ...Sample.projects]) _projects[p.id]!,
  ];
  List<Opportunity> get opportunities => [
    for (final o in [
      ...mine.opportunities,
      ...Sample.opportunities,
      ...Sample.houseOnlyRoles,
    ])
      switch (roleEdits[o.id]) {
        null => o,
        final e => o.copyWith(city: e.city, dates: e.dates, about: e.about),
      }.copyWith(project: _renamed[o.project]),
  ];
  List<AppEvent> get events => [
    for (final e in [...mine.events, ...Sample.events]) eventEdits[e.id] ?? e,
  ];
  List<Post> get posts => [...mine.posts, ...Sample.posts];

  Opportunity opportunity(String id) =>
      opportunities.firstWhere((o) => o.id == id);
  AppEvent event(String id) => events.firstWhere((e) => e.id == id);

  /// Who posted an opportunity or hosts an event: an org name or a person's name.
  String ownerName(String id) => _orgs[id]?.name ?? _people[id]!.name;

  bool isOrg(String id) => _orgs.containsKey(id);

  List<FilmReview> reviews(String projectId) {
    final sample = Sample.reviews[projectId] ?? const <FilmReview>[];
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

  bool follows(String personId) => Sample.following.contains(personId);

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
    ref.watch(userContentProvider),
    ref.watch(viewerEditProvider),
    ref.watch(roleEditsProvider),
    ref.watch(myReviewsProvider),
    ref.watch(eventEditsProvider),
    ref.watch(projectEditsProvider),
  ),
);
