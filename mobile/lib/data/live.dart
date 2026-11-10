import 'e2e/keys.dart';
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  // Reloads here and hands the result over, rather than only marking the
  // data stale: screens under an open chat are paused, and a reload left
  // to them would wait until the chat is closed.
  void refresh() {
    reload?.cancel();
    reload = Timer(const Duration(milliseconds: 700), () async {
      try {
        final fresh = await ref.refresh(dbPersonalProvider(personId).future);
        if (ref.mounted) ref.read(personalProvider.notifier).set(fresh);
      } catch (e) {
        debugPrint('Refreshing failed: $e');
      }
    });
  }

  Map<String, dynamic> body(Map<String, dynamic> m) => switch (m['payload']) {
    final Map<String, dynamic> p => p,
    _ => m,
  };

  var joined = false;
  final channel = db
      .channel(
        'person:$personId',
        opts: const RealtimeChannelConfig(private: true),
      )
      .onBroadcast(
        event: 'message',
        callback: (m) async {
          final message = body(m);
          // The live event carries no text (it's stored encrypted): fetch
          // it, opened for this chat. Sent from a much older version: locked
          // on the phone.
          final text = message['sealed'] == true
              ? await _openText(db, message['id'] as String?)
              : message['body'] as String? ??
                    await MessageKeys.open(message['envelope']);
          final received = ref.read(conversationsProvider.notifier).receive({
            ...message,
            'body': text ?? PersonalRepository.cantOpen,
          });
          // A chat this phone doesn't have yet: reload to get it.
          if (!received) refresh();
        },
      )
      .onBroadcast(
        event: 'message_unsent',
        callback: (m) => ref
            .read(conversationsProvider.notifier)
            .unsent(body(m)['id'] as String),
      )
      .onBroadcast(event: 'notification', callback: (_) => refresh())
      .onBroadcast(event: 'changed', callback: (_) => refresh())
      .subscribe((status, error) {
        if (error != null || status != RealtimeSubscribeStatus.subscribed) {
          debugPrint('Live updates: $status ${error ?? ''}');
          return;
        }
        // Connected again after a drop (the app was in the background, or
        // the network went): what was sent meanwhile never arrived here.
        if (joined) refresh();
        joined = true;
      });

  // Clerk's tokens last about a minute and the connection keeps the one it
  // started with, so hand it a fresh one before the old one runs out.
  final keepSignedIn = Timer.periodic(
    const Duration(seconds: 30),
    (_) => db.realtime.setAuth(null),
  );

  // Away from the app the channel pauses; catch up on coming back, once
  // the network has had a moment to return.
  Timer? resumed;
  final lifecycle = AppLifecycleListener(
    onResume: () {
      refresh();
      resumed?.cancel();
      resumed = Timer(const Duration(seconds: 3), refresh);
    },
  );

  ref.onDispose(() {
    reload?.cancel();
    resumed?.cancel();
    keepSignedIn.cancel();
    lifecycle.dispose();
    unawaited(db.removeChannel(channel));
  });
});

/// A message's text, opened by the server for someone in its chat.
Future<String?> _openText(SupabaseClient db, String? id) async {
  if (id == null) return null;
  try {
    final row = await db
        .from('messages')
        .select('body:message_text')
        .eq('id', id)
        .maybeSingle();
    return row?['body'] as String?;
  } catch (e) {
    debugPrint('Opening a message failed: $e');
    return null;
  }
}
