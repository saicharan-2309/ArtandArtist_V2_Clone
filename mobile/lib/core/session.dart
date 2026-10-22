import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import 'storage/local_cache.dart';

/// Who is signed in on this device. The sample world is seeded per person,
/// so signing in as someone else starts the app's state afresh
/// (`switchViewer`). Until accounts come from the backend, this is the
/// stand-in for a session.
abstract final class AppSession {
  static const _key = 'viewer';
  static const actingKey = 'actingStart';
  static const policyKey = 'policyUpdate';
  static final _restart = ValueNotifier<int>(0);

  /// Shows app-wide messages, such as the one left by [switchTo].
  static final messenger = GlobalKey<ScaffoldMessengerState>();

  /// Reads the saved account before the app starts.
  static void load() {
    Sample.viewerId = LocalCache.prefs.get(_key) ?? 'kiran';
  }

  /// Signs in as [viewerId] and rebuilds every provider. [acting] is who
  /// they start as, [toast] is said once the app is back, and
  /// [policyUpdate] asks them to agree to updated Terms first.
  static void switchTo(
    String viewerId, {
    String acting = 'self',
    String? toast,
    bool policyUpdate = false,
  }) {
    final prefs = LocalCache.prefs
      ..put(_key, viewerId)
      ..put(actingKey, acting);
    policyUpdate ? prefs.put(policyKey, '1') : prefs.delete(policyKey);
    Sample.viewerId = viewerId;
    _restart.value++;
    if (toast != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => say(toast));
    }
  }

  /// A toast over the whole app, clear of the tab bar.
  static void say(String text) {
    final m = messenger.currentState;
    if (m == null) return;
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            108 + MediaQuery.paddingOf(m.context).bottom,
          ),
          content: Text(text),
        ),
      );
  }
}

/// Rebuilds its child with a fresh key whenever the session changes, so
/// the ProviderScope inside starts from the new person's seeds.
class SessionRoot extends StatelessWidget {
  const SessionRoot({required this.builder, super.key});

  final Widget Function() builder;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AppSession._restart,
      builder: (context, n, _) =>
          KeyedSubtree(key: ValueKey(n), child: builder()),
    );
  }
}
