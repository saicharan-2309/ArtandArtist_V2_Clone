import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/auth/clerk_session.dart';
import '../core/router/app_router.dart';
import '../core/router/routes.dart';
import '../features/notifications/notifications_sheet.dart';

// Firebase is moving phones to installation IDs (register/onRegistered),
// marking registration tokens deprecated. The push function addresses
// phones by token, which FCM still serves; move both together once the
// server side of installation IDs is documented.
// ignore_for_file: deprecated_member_use

/// Phone notifications. Firebase gives this phone an address; it's saved
/// against the signed-in account, and the database's `push` function
/// sends there when a message or notification arrives while the app is
/// closed. Signing out forgets the address.
abstract final class Push {
  static bool _ready = false;

  /// Done once the phone has asked about notifications (or there was
  /// nothing to ask), so other prompts don't land on top of Android's.
  static Future<void> get asked => _asked.future;
  static var _asked = Completer<void>();

  /// Starts Firebase; without it (no google-services.json, or a test) the
  /// app runs without notifications.
  static Future<void> init() async {
    // The web version has no notifications (yet): browsers need their own
    // Firebase set-up.
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
      _ready = true;
    } catch (e) {
      debugPrint('Notifications are off: $e');
    }
  }

  /// Stops notifications to this phone for the account signing out.
  /// Takes at most a few seconds: signing out waits for it.
  static Future<void> forget() async {
    if (!_ready) return;
    try {
      await () async {
        final token = await FirebaseMessaging.instance.getToken();
        if (token != null) {
          await Supabase.instance.client
              .from('push_tokens')
              .delete()
              .eq('token', token);
        }
        await FirebaseMessaging.instance.deleteToken();
      }().timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('Forgetting this phone failed: $e');
    }
  }

  /// Where a tapped notification leads; null for the notifications sheet.
  static String? pathFor(Map<String, dynamic> data) {
    final id = data['id'] as String? ?? '';
    if (id.isEmpty) return null;
    return switch (data['type']) {
      'conversation' => Paths.conversation(id),
      'project' || 'house_project' => Paths.project(id),
      'person' => Paths.person(id),
      'post' => Paths.post(id),
      'event' => Paths.event(id),
      'role' => Paths.opportunity(id),
      'report' => Paths.moderation,
      _ => null,
    };
  }
}

/// While someone is signed in: ask once for permission, save this phone's
/// address (and any new one Firebase hands out), and open what a tapped
/// notification is about.
final pushRegistrationProvider = Provider.autoDispose.family<void, String>((
  ref,
  personId,
) {
  if (Push._asked.isCompleted) Push._asked = Completer<void>();
  if (!Push._ready) {
    Push._asked.complete();
    return;
  }
  final messaging = FirebaseMessaging.instance;
  final account = ClerkSession.state?.user?.id;

  Future<void> save(String token) async {
    if (account == null) return;
    try {
      await Supabase.instance.client.from('push_tokens').upsert({
        'token': token,
        'profile_id': account,
        'platform': Platform.isIOS ? 'ios' : 'android',
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Saving this phone for notifications failed: $e');
    }
  }

  void open(RemoteMessage m) {
    final router = ref.read(routerProvider);
    if (Push.pathFor(m.data) case final path?) {
      router.push(path);
      return;
    }
    // Everything else is in the notifications sheet, over Home.
    router.go('/home');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (rootNavigatorKey.currentContext case final context?) {
        showNotificationsSheet(context);
      }
    });
  }

  unawaited(() async {
    try {
      final allowed = await messaging.requestPermission();
      if (!Push._asked.isCompleted) Push._asked.complete();
      if (allowed.authorizationStatus == AuthorizationStatus.denied) return;
      // On iPhone, Firebase's address needs Apple's first, which can take
      // a moment after permission; until it arrives getToken throws.
      if (Platform.isIOS) {
        for (var i = 0; i < 10; i++) {
          if (await messaging.getAPNSToken() != null) break;
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
      if (await messaging.getToken() case final token?) await save(token);
      // Opened from a notification while the app was closed.
      if (await messaging.getInitialMessage() case final m?) open(m);
    } catch (e) {
      // Saved later through onTokenRefresh once the phone has an address.
      if (!Push._asked.isCompleted) Push._asked.complete();
      debugPrint('Notifications setup failed: $e');
    }
  }());

  final refreshed = messaging.onTokenRefresh.listen(save);
  final tapped = FirebaseMessaging.onMessageOpenedApp.listen(open);
  ref.onDispose(() {
    refreshed.cancel();
    tapped.cancel();
  });
});
