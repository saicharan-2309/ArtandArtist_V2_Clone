import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';

/// Posts, roles, events and projects the viewer created on this device.
/// Local until publishing is backed by the API.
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

  int _seq = 0;

  /// A fresh id for something the viewer creates ("u-post-1").
  String nextId(String kind) => 'u-$kind-${++_seq}';

  void addPost(Post p) => state = state.copyWith(posts: [p, ...state.posts]);

  void addOpportunity(Opportunity o) =>
      state = state.copyWith(opportunities: [o, ...state.opportunities]);

  void addEvent(AppEvent e) =>
      state = state.copyWith(events: [e, ...state.events]);

  void addOrg(Org o) => state = state.copyWith(orgs: [...state.orgs, o]);

  void addProject(Project p) =>
      state = state.copyWith(projects: [p, ...state.projects]);
}

final userContentProvider = NotifierProvider<UserContentNotifier, UserContent>(
  UserContentNotifier.new,
);
