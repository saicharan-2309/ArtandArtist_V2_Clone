import 'e2e/keys.dart';
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/presentation/auth_gate.dart';
import '../features/inbox/inbox_data.dart';
import 'personal.dart';

/// Live updates while someone is signed in. The database sends to each
/// person's private channel, `person:<id>`, whenever something concerning
/// them changes. A new message is added to its chat at once; anything else
/// (a notification, interest, a credit, an event request) reloads their
/// own data, a moment later so a burst of changes reloads once. Coming
/// back to the app reloads too.
final liveUpdatesProvider = Provider.autoDispose.family<void, String>((
  ref,
  personId,
) {
  final db = Supabase.instance.client;
  Timer? reload;
  void refresh() {
    reload?.cancel();
    reload = Timer(
      const Duration(milliseconds: 700),
      () => ref.invalidate(dbPersonalProvider(personId)),
    );
  }

  Map<String, dynamic> body(Map<String, dynamic> m) => switch (m['payload']) {
    final Map<String, dynamic> p => p,
    _ => m,
  };

  final channel = db
      .channel(
        'person:$personId',
        opts: const RealtimeChannelConfig(private: true),
      )
      .onBroadcast(
        event: 'message',
        callback: (m) async {
          final message = body(m);
          final text = await MessageKeys.open(
            message['envelope'],
            from: message['sender_id'] as String?,
          );
          final received = ref.read(conversationsProvider.notifier).receive({
            ...message,
            'body': text ?? PersonalRepository.cantOpen,
            'encrypted': true,
          });
          // A chat this phone doesn't have yet: reload to get it.
          if (!received) refresh();
        },
      )
      .onBroadcast(event: 'notification', callback: (_) => refresh())
      .onBroadcast(event: 'changed', callback: (_) => refresh())
      // Another of their phones asks for the message key, or was answered.
      .onBroadcast(
        event: 'key_link',
        callback: (_) => ref.invalidate(keyLinksProvider(personId)),
      )
      .subscribe((status, error) {
        if (error != null || status != RealtimeSubscribeStatus.subscribed) {
          debugPrint('Live updates: $status ${error ?? ''}');
        }
      });

  // Clerk's tokens last about a minute and the connection keeps the one it
  // started with, so hand it a fresh one before the old one runs out.
  final keepSignedIn = Timer.periodic(
    const Duration(seconds: 30),
    (_) => db.realtime.setAuth(null),
  );

  // Away from the app the channel pauses; catch up on coming back.
  final lifecycle = AppLifecycleListener(
    onResume: () {
      refresh();
      ref.invalidate(keyLinksProvider(personId));
    },
  );

  ref.onDispose(() {
    reload?.cancel();
    keepSignedIn.cancel();
    lifecycle.dispose();
    unawaited(db.removeChannel(channel));
  });
});
