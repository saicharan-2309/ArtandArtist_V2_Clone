import 'dart:async';
import 'dart:io';

import 'package:artonym/data/models.dart';
import 'package:artonym/data/personal.dart';
import 'package:artonym/data/world.dart';
import 'package:artonym/app.dart';
import 'package:artonym/core/router/app_router.dart';
import 'package:artonym/core/storage/local_cache.dart';
import 'package:artonym/core/theme/appearance.dart';
import 'package:artonym/core/theme/tokens.dart';
import 'package:artonym/data/house.dart';
import 'package:artonym/data/sample_data.dart';
import 'package:artonym/shell/desktop.dart' show debugDesktop;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show DiagnosticsDebugCreator;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';

/// Opens every screen on sample data and fails on any build or layout
/// error (overflows included), in light and dark mode and as a house.
void main() {
  late Directory dir;

  setUpAll(() async {
    // Real fonts, so text measures as on a phone (the default test font
    // draws every glyph as a square and overflows everything).
    final jakarta = FontLoader(AppText.family);
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      jakarta.addFont(
        File(
          'assets/fonts/PlusJakartaSans-$w.ttf',
        ).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await jakarta.load();
    final serif = FontLoader(AppText.serif)
      ..addFont(
        File(
          'assets/fonts/InstrumentSerif-Regular.ttf',
        ).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    await serif.load();
    final telugu = FontLoader('NotoSansTelugu')
      ..addFont(
        File(
          'assets/fonts/NotoSansTelugu.ttf',
        ).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    await telugu.load();

    dir = await Directory.systemTemp.createTemp('artonym_test');
    Hive.init(dir.path);
    await Hive.openBox<String>(LocalCache.apiCacheBox);
    await Hive.openBox<String>(LocalCache.prefsBox);
  });

  // Hive keeps its files open for the whole run; the temp folder is left
  // for the OS to clear (closing Hive inside the test zone never returns).

  final discoverViews = <String>[
    for (final v in [
      'all',
      'posts',
      'people',
      'opportunities',
      'projects',
      'events',
      'reviews',
    ])
      '/discover?view=$v',
  ];

  const paths = [
    '/home',
    '/discover',
    '/inbox',
    '/profile',
    '/conversation/c-konark',
    '/person/arjun',
    '/person/tara',
    '/person/kiran/credits',
    '/person/arjun/reviews',
    '/org/konark',
    '/org/northstar',
    '/project/neela',
    '/project/dhoop',
    '/project/salt',
    '/film/dhoop/reviews',
    '/opportunity/o-neela-dop',
    '/opportunity/o-gaffer-arjun',
    '/opportunity/o-kiran-ac',
    '/event/ev-konark-crew',
    '/event/ev-kaaval-premiere',
    '/post/p1',
    '/post/p-raghu-telugu',
    '/settings',
    '/settings/account',
    '/settings/notifications',
    '/settings/privacy',
    '/settings/appearance',
    '/settings/help',
    '/settings/about',
    '/settings/blocked',
    '/settings/data',
    '/edit-profile',
    '/saved',
    '/network',
    '/compose/post',
    '/compose/collab/looking',
    '/compose/event',
    '/house/setup',
    '/house/list',
  ];

  Future<void> visitAll(
    WidgetTester tester, {
    required String appearance,
    String acting = 'self',
    String viewer = 'kiran',
    List<String> extra = const [],
    List<String>? routes,
    Size size = const Size(1080, 2400),
    double ratio = 2.75,
    World? world,
    Personal? personal,
    double textScale = 1,
  }) async {
    Sample.viewerId = viewer;
    addTearDown(() => Sample.viewerId = 'kiran');
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.reset);

    // Hive updates its in-memory copy at once; the disk write can finish
    // whenever (awaiting it inside the test's fake clock never returns).
    final box = Hive.box<String>(LocalCache.prefsBox);
    unawaited(box.put('onboarded', '1'));
    unawaited(box.put('appearance', appearance));
    expect(box.get('onboarded'), '1');

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(actingProvider.notifier).set(acting);
    if (world != null) container.read(worldProvider.notifier).set(world);
    if (personal != null) {
      container.read(personalProvider.notifier).set(personal);
    }
    expect(container.read(appearanceProvider), appearance);

    // Collect every problem so one run lists them all.
    final problems = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      final info = [
        for (final e in d.informationCollector?.call() ?? const [])
          e.toString(),
      ];
      // A source line if there is one; otherwise the widget that overflowed.
      final where = info.firstWhere(
        (l) => l.contains('lib/') && l.contains('.dart:'),
        orElse: () => info
            .firstWhere((l) => l.contains('Render'), orElse: () => '')
            .split('\n')
            .first,
      );
      final summary = d.exceptionAsString().split('\n').first;
      // The widget that overflowed, as written in our code.
      final creator = (d.informationCollector?.call() ?? const [])
          .whereType<DiagnosticsDebugCreator>()
          .map((e) => e.value.toString().split('\n').first)
          .join(' ');
      problems.add('$summary $where $creator');
    };
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ArtonymApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    final router = container.read(routerProvider);

    for (final p in [...(routes ?? paths), ...extra]) {
      final before = problems.length;
      router.go(p);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      for (var i = before; i < problems.length; i++) {
        problems[i] = '$p: ${problems[i]}';
      }
      if (find.byType(ErrorWidget).evaluate().isNotEmpty) {
        problems.add('$p: error widget shown');
      }
    }
    FlutterError.onError = previous;
    expect(
      problems.toSet().toList(),
      isEmpty,
      reason: '$appearance, acting as $acting, ${size.width / ratio}dp wide',
    );
    expect(router, isA<GoRouter>());
  }

  testWidgets('every screen builds in light mode', (tester) async {
    await visitAll(tester, appearance: 'Light');
  });

  testWidgets('every screen builds in dark mode', (tester) async {
    await visitAll(tester, appearance: 'Dark');
  });

  testWidgets('every screen builds while acting as a house', (tester) async {
    // Only Aditi acts for houses in the sample world.
    await visitAll(
      tester,
      appearance: 'Light',
      viewer: 'aditi',
      acting: 'konark',
      extra: const [
        '/house/project/neela',
        '/house/project/kaal',
        '/house/konark/members',
        '/conversation/c-aditi-kiran',
      ],
    );
  });

  testWidgets('every screen builds for a new person on database data', (
    tester,
  ) async {
    // What a newcomer's database view looks like: private people, unshared
    // projects and house-only roles are hidden; they follow no one.
    final sample = World.sample();
    const meenu = Person(
      id: 'u-meenu',
      name: 'Meenu Joseph',
      role: 'Editor',
      craft: 'editor',
      city: 'Kochi',
      years: 0,
      languages: ['Malayalam', 'English'],
      openToWork: true,
    );
    await visitAll(
      tester,
      appearance: 'Light',
      viewer: meenu.id,
      world: World(
        people: [
          for (final p in sample.people)
            if (!p.isPrivate) p,
          meenu,
        ],
        orgs: sample.orgs,
        projects: [
          for (final p in sample.projects)
            if (p.shared) p,
        ],
        opportunities: [
          for (final o in sample.opportunities)
            if (!o.id.startsWith('r-neela-private')) o,
        ],
        events: sample.events,
        posts: sample.posts,
        reviews: sample.reviews,
        following: const {},
      ),
      extra: discoverViews,
    );
  });

  // A brand-new site: almost nothing in the database yet (no films, no
  // reviews). Every page, every Discover view, must still open.
  testWidgets('every screen builds on a nearly empty database', (tester) async {
    const meenu = Person(
      id: 'u-meenu',
      name: 'Meenu Joseph',
      role: '',
      craft: '',
      city: 'Kochi',
      years: 0,
      languages: ['Malayalam'],
    );
    await visitAll(
      tester,
      appearance: 'Light',
      viewer: meenu.id,
      // Signed in, as everyone on the site is (Home comes from the data),
      // on the pages a newcomer has: the sample's films don't exist here.
      personal: Personal(
        personId: meenu.id,
        conversations: const [],
        muted: const {},
        notifications: const [],
        unreadNotifications: const {},
        interestsSent: const {},
        withdrawnSent: const {},
        interestsReceived: const [],
        houseInterests: const [],
        houseWithdrawn: const [],
        interestReview: const {},
        memberships: const [],
        saved: const {},
        blocked: const {},
        profile: const {'id': 'x'},
        associations: const [],
        eventRequests: const [],
      ),
      routes: const [
        '/home',
        '/inbox',
        '/profile',
        '/saved',
        '/network',
        '/edit-profile',
        '/settings',
        '/settings/account',
        '/compose/post',
        '/compose/event',
        '/house/setup',
        '/nonexistent-page',
      ],
      world: const World(
        people: [meenu],
        orgs: [],
        projects: [],
        opportunities: [],
        events: [],
        posts: [],
        reviews: {},
        following: {},
      ),
      extra: discoverViews,
    );
  });

  testWidgets('every screen builds signed in, with Home from the database', (
    tester,
  ) async {
    // Signed in, Home and the network page are built from the data rather
    // than the prototype's cards: a newcomer who follows no one, then
    // Kiran with his follows.
    final sample = World.sample();
    Personal personal(String id) => Personal(
      personId: id,
      conversations: const [],
      muted: const {},
      notifications: const [],
      unreadNotifications: const {},
      interestsSent: const {},
      withdrawnSent: const {},
      interestsReceived: const [],
      houseInterests: const [],
      houseWithdrawn: const [],
      interestReview: const {},
      memberships: const [],
      saved: const {},
      blocked: const {},
      profile: const {'id': 'x'},
      associations: const [],
      eventRequests: const [],
    );
    await visitAll(
      tester,
      appearance: 'Light',
      viewer: 'kiran',
      world: sample,
      personal: personal('kiran'),
    );
    await visitAll(
      tester,
      appearance: 'Dark',
      viewer: 'kiran',
      world: World(
        people: sample.people,
        orgs: sample.orgs,
        projects: sample.projects,
        opportunities: sample.opportunities,
        events: sample.events,
        posts: sample.posts,
        reviews: sample.reviews,
        following: const {},
      ),
      personal: personal('kiran'),
    );
  });

  // The web app on a computer: sidebar, wide pages, composers as dialogs.
  testWidgets('every screen builds on a desktop browser (1440 × 900)', (
    tester,
  ) async {
    debugDesktop = true;
    addTearDown(() => debugDesktop = false);
    await visitAll(
      tester,
      appearance: 'Light',
      size: const Size(1440, 900),
      ratio: 1,
      extra: [
        for (final v in [
          'posts',
          'people',
          'opportunities',
          'projects',
          'events',
          'reviews',
          'all',
        ])
          '/discover?view=$v',
      ],
    );
  });

  // The narrowest desktop window: Home's two columns at their tightest.
  testWidgets('every screen builds on a desktop browser (1024 × 768)', (
    tester,
  ) async {
    debugDesktop = true;
    addTearDown(() => debugDesktop = false);
    await visitAll(
      tester,
      appearance: 'Light',
      size: const Size(1024, 768),
      ratio: 1,
      extra: [
        for (final v in [
          'posts',
          'people',
          'opportunities',
          'projects',
          'events',
          'reviews',
          'all',
        ])
          '/discover?view=$v',
      ],
    );
  });

  testWidgets('every screen fits a small phone (360 × 640)', (tester) async {
    await visitAll(
      tester,
      appearance: 'Light',
      size: const Size(720, 1280),
      ratio: 2,
    );
  });

  // Many phones run larger system text; nothing may overflow or clash.
  testWidgets('every screen fits a small phone with large system text', (
    tester,
  ) async {
    await visitAll(
      tester,
      appearance: 'Light',
      size: const Size(720, 1280),
      ratio: 2,
      textScale: 1.3,
    );
  });
}
