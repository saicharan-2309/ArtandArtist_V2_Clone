import 'sync.dart';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';

/// Posts, roles, events and projects the viewer created on this device.
/// Signed in, each is also saved to the database; until the next load
/// it shows from here.
class UserContent {
  const UserContent({
    this.posts = const [],
    this.opportunities = const [],
    this.events = const [],
    this.projects = const [],
    this.orgs = const [],
  });

  /// Production houses the viewer set up.
  final List<Org> orgs;
  final List<Post> posts;
  final List<Opportunity> opportunities;
  final List<AppEvent> events;
  final List<Project> projects;

  UserContent copyWith({
    List<Post>? posts,
    List<Opportunity>? opportunities,
    List<AppEvent>? events,
    List<Project>? projects,
    List<Org>? orgs,
  }) => UserContent(
    orgs: orgs ?? this.orgs,
    posts: posts ?? this.posts,
    opportunities: opportunities ?? this.opportunities,
    events: events ?? this.events,
    projects: projects ?? this.projects,
  );
}

class UserContentNotifier extends Notifier<UserContent> {
  @override
  UserContent build() => const UserContent();

  static final _random = Random.secure();

  /// A fresh id for something the viewer creates, in the database's
  /// format, so it keeps the same id once saved.
  String nextId(String kind) => [
    for (var i = 0; i < 16; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  DbSync get _sync => ref.read(dbSyncProvider);

  void addPost(Post p) {
    state = state.copyWith(posts: [p, ...state.posts]);
    _sync.createPost(p);
  }

  /// [projectId] is the project the role belongs to, when there is one.
  void addOpportunity(Opportunity o, {String? projectId}) {
    state = state.copyWith(opportunities: [o, ...state.opportunities]);
    _sync.createRole(o, projectId: projectId);
  }

  void addEvent(AppEvent e) {
    state = state.copyWith(events: [e, ...state.events]);
    _sync.createEvent(e);
  }

  void addOrg(Org o) => state = state.copyWith(orgs: [...state.orgs, o]);

  void addProject(Project p) {
    state = state.copyWith(projects: [p, ...state.projects]);
    _sync.createProject(p);
  }
}

final userContentProvider = NotifierProvider<UserContentNotifier, UserContent>(
  UserContentNotifier.new,
);
