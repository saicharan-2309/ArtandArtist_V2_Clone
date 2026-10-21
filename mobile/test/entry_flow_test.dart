import 'dart:io';

import 'package:artonym/core/storage/local_cache.dart';
import 'package:artonym/core/theme/app_theme.dart';
import 'package:artonym/features/entry/entry_flow.dart';
import 'package:artonym/core/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// Walks sign-up by email through the agreement and the four steps.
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
    final dir = await Directory.systemTemp.createTemp('artonym_entry');
    Hive.init(dir.path);
    await Hive.openBox<String>(LocalCache.apiCacheBox);
    await Hive.openBox<String>(LocalCache.prefsBox);
  });

  testWidgets('sign up by email reaches the setup steps', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    // Phones with accessibility services on build the semantics tree.
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const EntryFlow(skipIntro: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('Continue with email');
    await tester.enterText(find.byType(TextField).first, 'nila@example.com');
    await tester.pumpAndSettle();
    await tap('Continue');
    expect(find.text('Check your email'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Use code 2 4 6 8 1 0'));
    await tester.pumpAndSettle();
    expect(find.text('Before you join'), findsOneWidget);

    // Terms first, then age: the order people tick them.
    await tester.tap(find.textContaining('I agree to the', findRichText: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text("I'm 18 or older"));
    await tester.pumpAndSettle();
    await tap('Agree and continue');
    expect(find.text('About you'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Nila Varghese');
    await tester.pumpAndSettle();
    await tap('Cinematography');
    await tap('Continue');
    expect(find.text('What brings you here?'), findsOneWidget);

    await tap('Find work');
    await tap('Continue');
    expect(find.text('Where you work'), findsOneWidget);

    await tap('Hyderabad');
    await tap('Continue');
    expect(find.text('Show your work'), findsOneWidget);
    semantics.dispose();
  });
}
