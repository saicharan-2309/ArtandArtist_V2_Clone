import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/catalog.dart';
import '../../data/sample_data.dart';

/// Paths for screens pushed over the tabs. Kept in one place so links stay
/// consistent between cards, rows and deep links.
abstract final class Paths {
  static String person(String id) => '/person/$id';
  static String org(String id) => '/org/$id';
  static String project(String id) => '/project/$id';
  static String opportunity(String id) => '/opportunity/$id';
  static String event(String id) => '/event/$id';
  static String conversation(String id) => '/conversation/$id';

  /// [by]: opened from someone's profile, so only their posts follow.
  static String post(String id, {String? by}) =>
      by == null ? '/post/$id' : '/post/$id?by=$by';
  static String filmReviews(String id) => '/film/$id/reviews';

  /// An independent project as its owner runs it: roles, people, sharing.
  static String myProject(String id) => '/my-project/$id';
  static String credits(String id) => '/person/$id/credits';
  static String association(String creditId) => '/association/$creditId';
  static String settings([String? page]) =>
      page == null ? '/settings' : '/settings/$page';
  static const saved = '/saved';

  /// Reports, for moderators.
  static const moderation = '/moderation';
  static const network = '/network';

  /// The viewer's followers, following or connections (`tab`).
  static String connections(String tab) => '/connections/$tab';
  static const editProfile = '/edit-profile';
  static const composePost = '/compose/post';

  /// [edit] reopens an event the viewer runs; [project] links a new one.
  static String composeEvent({String? edit, String? project}) => Uri(
    path: '/compose/event',
    queryParameters: {'edit': ?edit, 'project': ?project},
  ).toString();
  static const newProject = '/compose/project';
  static String composeCollab(String intent) => '/compose/collab/$intent';

  /// The public link for [path], for sharing outside the app. With www:
  /// the bare address forwards there, and links that open the app must
  /// not forward (see IncomingLinks).
  static String web(String path) => 'https://$webHost$path';
  static const webHost = 'www.artandartist.co.in';

  /// What a shared link in a message points to: a post, profile, house,
  /// project, role or event in the app, or null for any other text. Links
  /// sent before the move to [webHost] (and without www) count too.
  static ({String path, String? label})? shared(String text) {
    final m = _sharedLink.firstMatch(text.trim());
    if (m == null) return null;
    return (path: '/${m[2]}/${m[3]}', label: m[1]);
  }

  static final _sharedLink = RegExp(
    r'^(?:([\s\S]+?) · )?https://(?:www\.)?artandartist\.(?:co\.)?in/'
    r'(post|person|org|project|opportunity|event)/([A-Za-z0-9_-]+)/?$',
  );
}

extension AppNav on BuildContext {
  /// Opens a person's or a house's page; the viewer goes to their own tab.
  void openParty(WidgetRef ref, String id) {
    if (id == Sample.viewerId) {
      go('/profile');
    } else if (ref.read(catalogProvider).isOrg(id)) {
      push(Paths.org(id));
    } else {
      push(Paths.person(id));
    }
  }
}
