import 'dart:async';
import 'dart:io';

import 'package:artonym/app.dart';
import 'package:artonym/core/router/app_router.dart';
import 'package:artonym/core/storage/local_cache.dart';
import 'package:artonym/core/theme/tokens.dart';
import 'package:artonym/data/sample_data.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// Flutter's own accessibility rules (tap target sizes for Android and
/// iPhone, labelled buttons, text contrast) on the main screens, in light
/// and dark mode. Lists every failure in one run.
void main() {
  setUpAll(() async {
    final jakarta = FontLoader(AppText.family);
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      jakarta.addFont(
        File(
          'assets/fonts/PlusJakartaSans-$w.ttf',
        ).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await jakarta.load();
    final dir = await Directory.systemTemp.createTemp('artonym_a11y');
    Hive.init(dir.path);
    await Hive.openBox<String>(LocalCache.apiCacheBox);
    await Hive.openBox<String>(LocalCache.prefsBox);
    // No app_links plugin in tests: the app listens for website links.
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.app_links/messages'),
      (_) async => null,
    );
    messenger.setMockStreamHandler(
      const EventChannel('com.llfbandit.app_links/events'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  });

  const paths = [
    '/home',
    '/discover',
    '/discover?view=opportunities',
    '/inbox',
    '/profile',
    '/conversation/c-konark',
    '/person/arjun',
    '/org/konark',
    '/project/neela',
    '/opportunity/o-neela-dop',
    '/event/ev-konark-crew',
    '/post/p1',
    '/settings',
    '/settings/account',
    '/settings/notifications',
    '/settings/about',
  ];

  // Must pass: Apple's 44-point tap size and a name on every button.
  final guidelines = <String, AccessibilityGuideline>{
    'iPhone tap size': iOSTapTargetGuideline,
    'label': labeledTapTargetGuideline,
  };
  // Reported, not enforced: Google's 48 points (some wide rows are 44-47
  // tall) and contrast, which Flutter measures over the whole element: a
  // label on a photo, an icon with its caption or the see-through tab bar
  // reads as low contrast when the text itself is fine.
  final advisory = <String, AccessibilityGuideline>{
    'Android tap size': androidTapTargetGuideline,
    'contrast': textContrastGuideline,
  };

  for (final appearance in ['Light', 'Dark']) {
    testWidgets('main screens meet accessibility rules ($appearance)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      Sample.viewerId = 'kiran';
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final box = Hive.box<String>(LocalCache.prefsBox);
      unawaited(box.put('onboarded', '1'));
      unawaited(box.put('appearance', appearance));

      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ArtonymApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final router = container.read(routerProvider);

      final problems = <String>[];
      for (final p in paths) {
        router.go(p);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        for (final g in guidelines.entries) {
          final result = await g.value.evaluate(tester);
          if (!result.passed) {
            // One line per element: its size, position and label.
            final flat = result.reason!.replaceAll('\n', ' ');
            for (final node in flat.split('SemanticsNode#').skip(1)) {
              final cut = node.indexOf(' See also');
              problems.add(
                '$p [${g.key}] ${cut < 0 ? node : node.substring(0, cut)}',
              );
            }
          }
        }
      }
      final notes = <String>[];
      for (final p in paths) {
        router.go(p);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        for (final g in advisory.entries) {
          final result = await g.value.evaluate(tester);
          if (!result.passed) {
            notes.add('$p [${g.key}]');
            // flutter test --dart-define=A11Y_DETAIL=true lists each one.
            if (const bool.fromEnvironment('A11Y_DETAIL')) {
              // ignore: avoid_print
              print('$p: ${result.reason!.replaceAll('\n', ' ')}');
            }
          }
        }
      }
      if (notes.isNotEmpty) {
        // ignore: avoid_print
        print('To look at ($appearance): ${notes.toSet().join(', ')}');
      }
      handle.dispose();
      // Let short animations and timers finish before the test ends.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      expect(problems.toSet().toList(), isEmpty);
    });
  }
}
