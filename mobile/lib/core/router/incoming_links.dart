import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../shell/app_shell.dart';

/// Website links that open the app (Android App Links, iPhone Universal
/// Links). A shared profile, house, role, project, event or post on
/// www.artandartist.co.in opens here when the app is installed, and in the
/// browser otherwise. The website proves the app is its own with
/// /.well-known/assetlinks.json and apple-app-site-association (hosting/).
///
/// Opened before sign-in, the link waits (with its card shown at sign-in,
/// see SharedLink) and opens once the app is up.
abstract final class IncomingLinks {
  /// The website's addresses. Links shared before update 1.1 have no www;
  /// those open the website, which also works.
  static const hosts = {'www.artandartist.co.in', 'artandartist.co.in'};

  /// The pages a link can open.
  static const kinds = {
    'person',
    'org',
    'project',
    'opportunity',
    'event',
    'post',
  };

  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  /// The app's page for [uri], or null for anything else.
  static String? pathFor(Uri uri) {
    if (uri.scheme != 'https' || !hosts.contains(uri.host)) return null;
    final parts = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (parts.length != 2 || !kinds.contains(parts[0])) return null;
    if (!_id.hasMatch(parts[1])) return null;
    return '/${parts[0]}/${parts[1]}';
  }

  static StreamSubscription<Uri>? _links;

  /// The router on screen. Signing in starts the app's state afresh with a
  /// new router, so links go to the latest one, not the first.
  static GoRouter? _router;
  static String? _last;
  static DateTime _lastAt = DateTime(0);

  /// Starts listening (phones only; the website is these links already).
  /// Called again with each new router.
  static Future<void> start(GoRouter router) async {
    _router = router;
    if (kIsWeb || _links != null) return;
    final app = AppLinks();
    _links = app.uriLinkStream.listen(
      (uri) => _open(uri),
      onError: (Object e) => debugPrint('Link stream: $e'),
    );
    // The link that opened the app: the stream may have given it to an
    // earlier listener (Clerk's) before this one.
    try {
      if (await app.getInitialLink() case final uri?) _open(uri);
    } catch (e) {
      debugPrint('Opening link: $e');
    }
  }

  static void _open(Uri uri) {
    final path = pathFor(uri);
    final router = _router;
    if (path == null || router == null) return;
    // The same link from both the stream and the opening link: once.
    final now = DateTime.now();
    if (path == _last && now.difference(_lastAt).inSeconds < 3) return;
    _last = path;
    _lastAt = now;
    if (AppShell.ready) {
      router.push(path);
    } else {
      AppShell.pendingLink = path;
    }
  }
}
