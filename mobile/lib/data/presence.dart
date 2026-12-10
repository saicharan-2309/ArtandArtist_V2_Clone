import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/settings/settings_screen.dart';

/// Typing and online status. Both go over Realtime only: nothing is saved.
/// The database decides who may join each channel (see the migration
/// 20261210000000_typing_and_online): only the people in a chat hear its
/// typing, and only people who share a chat with someone can see whether
/// they're online, unless they've turned "Show when I'm online" off.

/// A stored id (32 hex characters; older ones may have dashes). Chats and
/// people made on this phone have a temporary id until they're saved.
final _uuid = RegExp(
  r'^[0-9a-f]{8}-?[0-9a-f]{4}-?[0-9a-f]{4}-?[0-9a-f]{4}-?[0-9a-f]{12}$',
);

/// The settings switch for "Show when I'm online".
const showOnlineKey = 'p-online';

/// Marks the signed-in person online while the app is open and on screen,
/// unless they've turned "Show when I'm online" off.
final myPresenceProvider = Provider.autoDispose.family<void, String>((
  ref,
  personId,
) {
  final show = ref.watch(prefsProvider.select((p) => p.on(showOnlineKey)));
  if (!show || !_uuid.hasMatch(personId)) return;
  final db = Supabase.instance.client;
  var visible = true;
  var joined = false;
  var tries = 0;
  Timer? retry;
  RealtimeChannel? channel;

  void track() {
    if (joined && visible) unawaited(channel?.track({'person': personId}));
  }

  void join() {
    channel = db
        .channel(
          'online:$personId',
          opts: RealtimeChannelConfig(
            private: true,
            key: personId,
            enabled: true,
          ),
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            // Joined, or joined again after a drop: say so (again).
            joined = true;
            tries = 0;
            track();
          } else if (status == RealtimeSubscribeStatus.channelError) {
            // Just turned the switch on: the setting may still be on its
            // way to the database. Try again a few times.
            joined = false;
            final old = channel;
            if (old != null) unawaited(db.removeChannel(old));
            channel = null;
            if (++tries <= 3) {
              retry = Timer(Duration(seconds: 3 * tries), join);
            } else {
              debugPrint('Online status: $status ${error ?? ''}');
            }
          }
        });
  }

  join();

  // In the background, or the tab hidden: not online.
  final lifecycle = AppLifecycleListener(
    onShow: () {
      visible = true;
      track();
    },
    onHide: () {
      visible = false;
      if (joined) unawaited(channel?.untrack());
    },
  );

  ref.onDispose(() {
    retry?.cancel();
    lifecycle.dispose();
    if (channel case final c?) unawaited(db.removeChannel(c));
  });
});

/// Whether [personId] is online now. False for anyone who doesn't share a
/// chat with the signed-in person, or who hides it.
final onlineProvider = StreamProvider.autoDispose.family<bool, String>((
  ref,
  personId,
) {
  if (!_uuid.hasMatch(personId)) return Stream.value(false);
  final db = Supabase.instance.client;
  final out = StreamController<bool>();
  out.add(false);
  var closed = false;
  late final RealtimeChannel channel;
  channel = db
      .channel(
        'online:$personId',
        opts: const RealtimeChannelConfig(private: true),
      )
      .onPresenceSync((_) {
        final here = channel.presenceState().any(
          (s) => s.presences.any((p) => p.payload['person'] == personId),
        );
        if (!out.isClosed) out.add(here);
      })
      .subscribe((status, _) {
        if (status != RealtimeSubscribeStatus.subscribed && !out.isClosed) {
          out.add(false);
        }
        // Not allowed to see it (no chat together, or either of them hides
        // it): stop asking.
        if (status == RealtimeSubscribeStatus.channelError && !closed) {
          closed = true;
          unawaited(db.removeChannel(channel));
        }
      });
  ref.onDispose(() {
    unawaited(out.close());
    if (!closed) unawaited(db.removeChannel(channel));
  });
  return out.stream.distinct();
});

/// One open chat's typing: tells the others in it when this person is
/// typing, and [onTheirs] when someone on the other side is.
class ChatTyping {
  /// [chat] is the chat's id, which a chat just started here only gets
  /// once it's saved.
  ChatTyping({
    required Future<String> chat,
    required this.side,
    required this.onTheirs,
  }) {
    chat.then((id) {
      if (!_closed) _join(id);
    }, onError: (_) {});
  }

  bool _closed = false;

  void _join(String chat) {
    if (!_uuid.hasMatch(chat)) return;
    _channel = _db
        .channel('chat:$chat', opts: const RealtimeChannelConfig(private: true))
        .onBroadcast(
          event: 'typing',
          callback: (m) {
            final body = switch (m['payload']) {
              final Map<String, dynamic> p => p,
              _ => m,
            };
            if (body['side'] == side) return;
            final on = body['on'] != false;
            _theirsOff?.cancel();
            // A lost "stopped" can't leave it showing for good.
            if (on) _theirsOff = Timer(const Duration(seconds: 6), stopped);
            onTheirs(on);
          },
        )
        .subscribe();
  }

  final _db = Supabase.instance.client;

  /// Who this person speaks for here: themselves, or the house they act
  /// for in this chat. Their colleagues' typing isn't shown.
  final String side;
  final void Function(bool typing) onTheirs;

  RealtimeChannel? _channel;
  DateTime? _sentAt;
  Timer? _theirsOff;

  /// The other side stopped (or sent their message).
  void stopped() {
    _theirsOff?.cancel();
    onTheirs(false);
  }

  /// Call on each change to the message box.
  void changed(String text) {
    final c = _channel;
    if (c == null) return;
    if (text.trim().isEmpty) return done();
    final now = DateTime.now();
    if (_sentAt != null && now.difference(_sentAt!).inMilliseconds < 3000) {
      return;
    }
    _sentAt = now;
    unawaited(_send(c, true));
  }

  /// Sent, or the box emptied.
  void done() {
    final c = _channel;
    if (c == null || _sentAt == null) return;
    _sentAt = null;
    unawaited(_send(c, false));
  }

  Future<void> _send(RealtimeChannel c, bool on) async {
    try {
      await c.sendBroadcastMessage(
        event: 'typing',
        payload: {'side': side, 'on': on},
      );
    } catch (_) {
      // Typing is best effort.
    }
  }

  void dispose() {
    _closed = true;
    done();
    _theirsOff?.cancel();
    if (_channel case final c?) unawaited(_db.removeChannel(c));
  }
}
