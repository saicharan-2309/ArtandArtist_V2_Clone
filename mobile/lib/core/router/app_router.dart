import 'dart:math' as math;

import '../../data/world.dart';
import '../web/platform.dart';
import '../widgets/needs_loading.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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
import '../../features/inbox/inbox_split.dart';
import '../../features/inbox/inbox_screen.dart';
import '../../features/me/network_screen.dart';
import '../../features/profile/connections_screen.dart';
import '../../features/house/house_team_screen.dart';
import '../../features/create/independent_project_screen.dart';
import '../../features/me/saved_screen.dart';
import '../../features/profile/credits_screen.dart';
import '../../features/profile/association_screen.dart';
import '../../features/profile/edit_profile_screen.dart';
import '../../features/profile/org_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/settings/legal.dart';
import '../../features/settings/moderation_screen.dart';
import '../../features/settings/settings_route.dart';
import '../../features/shared/not_found_screen.dart';
import '../../shell/app_shell.dart';
import '../../shell/desktop.dart' show Desktop;

GoRoute _page(String path, Widget Function(GoRouterState s) build) =>
    GoRoute(path: path, builder: (_, s) => build(s));

String _id(GoRouterState s) => s.pathParameters['id']!;

/// A page about one thing, fetched first if it isn't loaded.
GoRoute _loaded(
  String path,
  WorldKind kind,
  Widget Function(String id) build,
) => _page(path, (s) => NeedsLoading(kind, _id(s), child: build(_id(s))));

/// Composers rise from the bottom, like the prototype's sheets; on a
/// desktop they open as a dialog over the page.
GoRoute _compose(
  String path,
  Widget Function(GoRouterState s) build,
) => GoRoute(
  path: path,
  pageBuilder: (context, s) => Desktop.of(context)
      ? _composeDialog(s, build(s))
      : CustomTransitionPage<void>(
          key: s.pageKey,
          child: build(s),
          transitionDuration: const Duration(milliseconds: 320),
          reverseTransitionDuration: const Duration(milliseconds: 240),
          // Less motion asked for: fade in rather than slide up.
          transitionsBuilder: (context, a, _, child) =>
              (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
              ? FadeTransition(opacity: a, child: child)
              : SlideTransition(
                  position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                      .animate(
                        CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
                      ),
                  child: child,
                ),
        ),
);

Page<void> _composeDialog(GoRouterState s, Widget child) =>
    CustomTransitionPage<void>(
      key: s.pageKey,
      opaque: false,
      // Closing asks first when something's been written, so a stray
      // click outside doesn't throw it away.
      barrierDismissible: false,
      barrierColor: const Color(0x80000000),
      transitionDuration: const Duration(milliseconds: 200),
      reverseTransitionDuration: const Duration(milliseconds: 160),
      transitionsBuilder: (_, a, _, child) {
        final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      child: Builder(
        builder: (context) {
          final media = MediaQuery.of(context);
          final w = math.min(680.0, media.size.width - 48);
          final h = math.min(860.0, media.size.height * 0.9);
          return Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                width: w,
                height: h,
                child: MediaQuery(
                  data: media.copyWith(
                    size: Size(w, h),
                    padding: EdgeInsets.zero,
                    viewPadding: EdgeInsets.zero,
                  ),
                  child: child,
                ),
              ),
            ),
          );
        },
      ),
    );

/// The navigator above the tabs, for things shown over the whole app.
final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>(
  (ref) => GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    // A mistyped or old link: a page that says so, not the router's error.
    errorBuilder: (_, _) => const NotFoundScreen(),
    // Links the router doesn't own (Clerk's sign-in return,
    // in.artonym.artonym://sso-callback) stay where the person is.
    redirect: (context, state) {
      final path = state.uri.path;
      const tabs = ['/home', '/discover', '/inbox', '/profile'];
      final start =
          state.uri.host == 'sso-callback' ||
          path == '/sso-callback' ||
          path.isEmpty ||
          path == '/';
      // In a browser, until the app is up each time; on a phone, until it
      // has first come up (later, website links arrive by IncomingLinks).
      if (kIsWeb ? !AppShell.ready : !AppShell.started) {
        if (!start && !tabs.contains(path) && !path.startsWith('/doc/')) {
          // A link opened before the app is up (a shared profile in the
          // browser, or a website link starting the app on a phone) goes
          // through sign-in and loading first; the app then opens it.
          // In a browser it's kept for the tab too: Google and Apple
          // sign-in load the page again.
          // Its path only: a phone may hand over the whole web address.
          AppShell.pendingLink = Uri(
            path: path,
            query: state.uri.hasQuery ? state.uri.query : null,
          ).toString();
          if (kIsWeb) webSaveLink(AppShell.pendingLink);
          return '/home';
        }
        // Back from Google or Apple (the router starts at /home then).
        if (kIsWeb) AppShell.pendingLink ??= webSavedLink();
      }
      return start ? '/home' : null;
    },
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
      _page('/conversation/:id', (s) => ChatRoute(_id(s))),
      _loaded('/person/:id', WorldKind.people, (id) => PersonScreen(id)),
      _loaded(
        '/person/:id/credits',
        WorldKind.people,
        (id) => CreditsScreen(id),
      ),
      _loaded('/org/:id', WorldKind.houses, (id) => OrgScreen(id)),
      _page('/association/:id', (s) => AssociationScreen(_id(s))),
      _loaded(
        '/person/:id/reviews',
        WorldKind.people,
        (id) => PersonReviewsScreen(id),
      ),
      _loaded('/project/:id', WorldKind.projects, (id) => ProjectScreen(id)),
      _loaded(
        '/film/:id/reviews',
        WorldKind.projects,
        (id) => FilmReviewsScreen(id),
      ),
      _loaded(
        '/opportunity/:id',
        WorldKind.roles,
        (id) => OpportunityScreen(id),
      ),
      _loaded('/event/:id', WorldKind.events, (id) => EventScreen(id)),
      _page(
        '/post/:id',
        (s) => NeedsLoading(
          WorldKind.posts,
          _id(s),
          child: PostsScreen(_id(s), authorId: s.uri.queryParameters['by']),
        ),
      ),
      _page('/settings', (_) => const SettingsRoute()),
      _page(
        '/settings/:page',
        (s) => SettingsRoute(page: s.pathParameters['page']),
      ),
      _page('/edit-profile', (_) => const EditProfileScreen()),
      // Terms, privacy and the other legal pages: open before sign-in too.
      _page(
        '/doc/:doc',
        (s) => LegalScreen(
          LegalDoc.values.firstWhere(
            (d) => d.name == s.pathParameters['doc'],
            orElse: () => LegalDoc.privacy,
          ),
        ),
      ),
      _page('/saved', (_) => const SavedScreen()),
      _page('/moderation', (_) => const ModerationScreen()),
      _page('/network', (_) => const NetworkScreen()),
      _loaded(
        '/my-project/:id',
        WorldKind.projects,
        (id) => IndependentProjectScreen(id),
      ),
      _page(
        '/connections/:tab',
        (s) => ConnectionsScreen(
          tab: NetworkTab.values.firstWhere(
            (t) => t.name == s.pathParameters['tab'],
            orElse: () => NetworkTab.followers,
          ),
        ),
      ),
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
      _loaded(
        '/house/project/:id',
        WorldKind.projects,
        (id) => HouseProjectScreen(id),
      ),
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
    ],
  ),
);
