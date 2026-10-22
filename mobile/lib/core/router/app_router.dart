import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../features/auth/presentation/auth_gate.dart';
import '../../features/create/compose_collab_screen.dart';
import '../../features/create/compose_event_screen.dart';
import '../../features/create/compose_post_screen.dart';
import '../../features/detail/event_screen.dart';
import '../../features/detail/opportunity_screen.dart';
import '../../features/detail/posts_screen.dart';
import '../../features/detail/project_screen.dart';
import '../../features/detail/reviews_screen.dart';
import '../../features/discover/discover_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/house/house_home.dart';
import '../../features/house/house_project_screen.dart';
import '../../features/house/house_setup_screen.dart';
import '../../features/inbox/conversation_screen.dart';
import '../../features/inbox/inbox_screen.dart';
import '../../features/me/network_screen.dart';
import '../../features/me/saved_screen.dart';
import '../../features/profile/credits_screen.dart';
import '../../features/profile/association_screen.dart';
import '../../features/profile/edit_profile_screen.dart';
import '../../features/profile/org_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/verification/presentation/verification_screen.dart';
import '../../shell/app_shell.dart';

GoRoute _page(String path, Widget Function(GoRouterState s) build) =>
    GoRoute(path: path, builder: (_, s) => build(s));

String _id(GoRouterState s) => s.pathParameters['id']!;

/// Composers rise from the bottom, like the prototype's sheets.
GoRoute _compose(String path, Widget Function(GoRouterState s) build) =>
    GoRoute(
      path: path,
      pageBuilder: (_, s) => CustomTransitionPage<void>(
        key: s.pageKey,
        child: build(s),
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        transitionsBuilder: (_, a, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );

/// The navigator above the tabs, for things shown over the whole app.
final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>(
  (ref) => GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    // Links the router doesn't own (Clerk's sign-in return,
    // in.artonym.artonym://sso-callback) stay where the person is.
    redirect: (context, state) =>
        state.uri.host == 'sso-callback' ||
            state.uri.path.isEmpty ||
            state.uri.path == '/'
        ? '/home'
        : null,
    observers: [SentryNavigatorObserver()],
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            AuthGate(child: AppShell(shell: shell)),
        branches: [
          StatefulShellBranch(
            routes: [_page('/home', (_) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [
              _page(
                '/discover',
                (s) => DiscoverScreen(view: s.uri.queryParameters['view']),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [_page('/inbox', (_) => const InboxScreen())],
          ),
          StatefulShellBranch(
            routes: [_page('/profile', (_) => const MyProfileScreen())],
          ),
        ],
      ),
      // Screens pushed over the tabs (root navigator, so the tab bar hides).
      _page('/conversation/:id', (s) => ConversationScreen(_id(s))),
      _page('/person/:id', (s) => PersonScreen(_id(s))),
      _page('/person/:id/credits', (s) => CreditsScreen(_id(s))),
      _page('/org/:id', (s) => OrgScreen(_id(s))),
      _page('/association/:id', (s) => AssociationScreen(_id(s))),
      _page('/person/:id/reviews', (s) => PersonReviewsScreen(_id(s))),
      _page('/project/:id', (s) => ProjectScreen(_id(s))),
      _page('/film/:id/reviews', (s) => FilmReviewsScreen(_id(s))),
      _page('/opportunity/:id', (s) => OpportunityScreen(_id(s))),
      _page('/event/:id', (s) => EventScreen(_id(s))),
      _page('/post/:id', (s) => PostsScreen(_id(s))),
      _page('/settings', (_) => const SettingsScreen()),
      _page(
        '/settings/:page',
        (s) => SettingsScreen(page: s.pathParameters['page']),
      ),
      _page('/edit-profile', (_) => const EditProfileScreen()),
      _page('/saved', (_) => const SavedScreen()),
      _page('/network', (_) => const NetworkScreen()),
      _compose('/compose/post', (_) => const ComposePostScreen()),
      _compose(
        '/compose/collab/:intent',
        (s) => ComposeCollabScreen(project: s.uri.queryParameters['project']),
      ),
      _compose(
        '/compose/event',
        (s) => ComposeEventScreen(
          editId: s.uri.queryParameters['edit'],
          projectId: s.uri.queryParameters['project'],
        ),
      ),
      _page('/house/project/:id', (s) => HouseProjectScreen(_id(s))),
      _page('/house/setup', (_) => const HouseSetupScreen()),
      _page('/house/list', (_) => const HouseListScreen()),
      _page(
        '/house/:org/members',
        (s) => HouseMembersScreen(s.pathParameters['org']!),
      ),
      _page(
        '/house/:org/all/:kind',
        (s) => HouseList(
          orgId: s.pathParameters['org']!,
          kind: s.pathParameters['kind']!,
        ),
      ),
      _page('/verification', (_) => const VerificationScreen()),
    ],
  ),
);
