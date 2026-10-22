import 'dart:async';
import 'dart:io';

import 'package:artonym/app.dart';
import 'package:artonym/core/router/app_router.dart';
import 'package:artonym/core/storage/local_cache.dart';
import 'package:artonym/core/theme/appearance.dart';
import 'package:artonym/core/theme/tokens.dart';
import 'package:artonym/data/house.dart';
import 'package:artonym/data/sample_data.dart';
import 'package:flutter/material.dart';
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
    Size size = const Size(1080, 2400),
    double ratio = 2.75,
  }) async {
    Sample.viewerId = viewer;
    addTearDown(() => Sample.viewerId = 'kiran');
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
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
    expect(container.read(appearanceProvider), appearance);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ArtonymApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    final router = container.read(routerProvider);

    // Collect every problem so one run lists them all.
    final problems = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      final where = d.informationCollector
          ?.call()
          .map((e) => e.toString())
          .firstWhere((l) => l.contains('.dart:'), orElse: () => '');
      final summary = d.exceptionAsString().split('\n').first;
      problems.add('$summary $where');
    };
    for (final p in [...paths, ...extra]) {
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

  testWidgets('every screen fits a small phone (360 × 640)', (tester) async {
    await visitAll(
      tester,
      appearance: 'Light',
      size: const Size(720, 1280),
      ratio: 2,
    );
  });
}
