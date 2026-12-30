import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint;

import 'package:image_picker/image_picker.dart' show XFile;

import '../../core/session.dart';
import '../../data/chat_media.dart';

import '../../core/router/routes.dart';
import '../../data/sync.dart';
import '../../data/personal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/app_photo.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../data/sample_data.dart';

/// The chips across the top of Inbox.
enum InboxFilter {
  all('All'),
  productions('Productions'),
  collabs('Collaborations');

  const InboxFilter(this.label);
  final String label;

  bool includes(Conversation c) => switch (this) {
    InboxFilter.all => true,
    InboxFilter.productions => c.orgOwned,
    InboxFilter.collabs => c.context.kind == ThreadKind.collab,
  };
}

class _FilterNotifier extends Notifier<InboxFilter> {
  @override
  InboxFilter build() => InboxFilter.all;
  void set(InboxFilter f) => state = f;
}

final inboxFilterProvider = NotifierProvider<_FilterNotifier, InboxFilter>(
  _FilterNotifier.new,
);

/// The viewer's conversations, newest first. Local only until messaging is
/// backed by Supabase.
class Conversations extends Notifier<List<Conversation>> {
  @override
  List<Conversation> build() {
    final loaded =
        ref.watch(personalProvider)?.conversations ?? Sample.conversations;
    if (_sending.isEmpty) return loaded;
    // Photos and videos still on their way aren't in the database yet:
    // keep them on screen through a reload.
    final sync = ref.read(dbSyncProvider);
    return [
      for (final c in loaded)
        c.copyWith(
          messages: [
            ...c.messages,
            for (final (chat, m) in _sending.values)
              if (sync.same(c.id, chat) && !c.messages.any((x) => x.id == m.id))
                m,
          ],
        ),
    ];
  }

  /// Photos and videos being sent, by message: their chat and message.
  final _sending = <String, (String, Message)>{};

  /// What's needed to try a failed one again, by message.
  final _retries = <String, Future<void> Function()>{};

  /// What stops one being sent, by message.
  final _cancels = <String, SendCancel>{};

  /// Sends a photo or video picked on the phone. It shows at once, while
  /// it's made smaller and uploaded (with how far it's got, and a button to
  /// stop it), then as sent; or as not sent, to try again or delete.
  void sendMedia(
    String id,
    XFile file, {
    required bool video,
    String? replyTo,
  }) => _sendFile(
    id,
    ChatMedia(
      kind: video ? 'video' : 'photo',
      sending: true,
      stage: video ? SendStage.waiting : SendStage.preparing,
    ),
    (step) => video
        ? prepareVideo(
            file,
            onStill: step.still,
            onStarted: step.started,
            onProgress: step.progress,
            cancel: step.cancel,
          )
        : preparePhoto(file),
    replyTo: replyTo,
  );

  /// Sends a document picked on the phone, the same way. [path]: where it
  /// is on the phone, if it's there as a file.
  void sendDocument(
    String id,
    XFile file, {
    required String name,
    String? path,
    String? replyTo,
  }) => _sendFile(
    id,
    ChatMedia(
      kind: 'file',
      name: name,
      sending: true,
      stage: SendStage.preparing,
    ),
    (_) => prepareDocument(file, path: path, name: name),
    replyTo: replyTo,
  );

  /// Sends a voice clip just recorded, the same way. [path]: where it is on
  /// the phone, if it's there as a file.
  void sendAudio(
    String id,
    XFile file, {
    required int seconds,
    String? path,
    String? replyTo,
  }) => _sendFile(
    id,
    ChatMedia(
      kind: 'audio',
      seconds: seconds,
      sending: true,
      stage: SendStage.preparing,
    ),
    (_) => prepareAudio(file, path: path, seconds: seconds),
    replyTo: replyTo,
  );

  /// Stops one being sent: it stays in the chat as not sent, to try again
  /// or delete.
  void cancelSend(String messageId) => _cancels[messageId]?.cancel();

  /// Takes one that wasn't sent out of the chat.
  void discardUnsent(String messageId) {
    _cancels.remove(messageId)?.cancel();
    _retries.remove(messageId);
    final chat = _sending.remove(messageId)?.$1;
    if (chat == null) return;
    _update(
      chat,
      (c) => c.copyWith(
        messages: [
          for (final m in c.messages)
            if (m.id != messageId) m,
        ],
      ),
    );
  }

  void _sendFile(
    String id,
    ChatMedia media,
    Future<PreparedMedia> Function(_PrepareStep step) prepare, {
    String? replyTo,
  }) {
    final c = byId(id);
    if (c == null) return;
    final messageId = newMessageId();
    final m = Message(
      id: messageId,
      fromMe: true,
      text: '',
      time: 'now',
      replyTo: replyTo,
      media: media,
    );
    _sending[messageId] = (id, m);
    _update(
      id,
      (c) =>
          c.copyWith(unread: 0, updated: 'now', messages: [...c.messages, m]),
    );
    PreparedMedia? ready;
    // Each try is numbered: one that was stopped and then tried again must
    // not change what the newer try shows.
    var tries = 0;
    // How far it's got, shown in steps (so the chat isn't redrawn for every
    // few kilobytes).
    var shown = -1;

    Future<void> attempt() async {
      final mine = ++tries;
      bool current() => tries == mine && _sending.containsKey(messageId);
      final cancel = _cancels[messageId] = SendCancel();
      void progress(SendStage stage, double done) {
        final step = (done * 100).floor();
        if (step == shown || cancel.cancelled || !current()) return;
        shown = step;
        _setMedia(
          messageId,
          media = media.copyWith(stage: stage, progress: done),
        );
      }

      // Stopped: shown as not sent at once (even while it waits its turn),
      // to try again or delete.
      cancel.whenCancelled(() {
        if (!current()) return;
        _retries[messageId] = attempt;
        _setMedia(
          messageId,
          media = media.copyWith(sending: false, failed: true),
        );
      });
      shown = -1;
      _setMedia(
        messageId,
        media = media.copyWith(
          sending: true,
          failed: false,
          stage: ready != null
              ? SendStage.uploading
              : media.isVideo
              ? SendStage.waiting
              : SendStage.preparing,
          progress: 0,
        ),
      );
      try {
        ready ??= await prepare(
          _PrepareStep(
            cancel: cancel,
            still: (still) {
              if (media.local == null && current()) {
                _setMedia(messageId, media = media.copyWith(local: still));
              }
            },
            started: () => progress(SendStage.preparing, 0),
            progress: (done) => progress(SendStage.preparing, done),
          ),
        );
        cancel.check();
        _setMedia(
          messageId,
          media = media.copyWith(
            local: ready,
            stage: SendStage.uploading,
            progress: 0,
          ),
        );
        shown = 0;
        final path = await ref
            .read(dbSyncProvider)
            .sendMediaMessage(
              id,
              c.asId,
              id: messageId,
              media: ready!,
              text: media.placeholder,
              replyTo: replyTo,
              onProgress: (done) => progress(SendStage.uploading, done),
              cancel: cancel,
            );
        if (!current()) return;
        _retries.remove(messageId);
        _cancels.remove(messageId);
        _setMedia(
          messageId,
          media = media.copyWith(path: path, sending: false),
        );
        _sending.remove(messageId);
      } on MediaRefused catch (e) {
        if (!current()) return;
        // Can't be sent at all (too long, too large): take it back out.
        _cancels.remove(messageId);
        _sending.remove(messageId);
        _retries.remove(messageId);
        _update(
          id,
          (c) => c.copyWith(
            messages: [
              for (final x in c.messages)
                if (x.id != messageId) x,
            ],
          ),
        );
        AppSession.say(e.message);
      } catch (e) {
        // Deleted while it was going, or tried again since.
        if (!current()) return;
        _cancels.remove(messageId);
        _retries[messageId] = attempt;
        if (media.sending) {
          _setMedia(
            messageId,
            media = media.copyWith(sending: false, failed: true),
          );
        }
        if (e is! SendCancelled) {
          debugPrint('Chat ${media.noun} not sent: $e');
          AppSession.say(
            "The ${media.noun} wasn't sent. Check your connection and tap "
            'Retry.',
          );
        }
      }
    }

    attempt();
  }

  /// Tries a photo, video or document that failed to send again.
  void retry(String messageId) => _retries[messageId]?.call();

  void _setMedia(String messageId, ChatMedia media) {
    if (_sending[messageId] case (final chat, final m)) {
      _sending[messageId] = (chat, m.withMedia(media));
    }
    state = [
      for (final c in state)
        c.messages.any((m) => m.id == messageId)
            ? c.copyWith(
                messages: [
                  for (final m in c.messages)
                    m.id == messageId ? m.withMedia(media) : m,
                ],
              )
            : c,
    ];
  }

  /// Marks the chat read here and in the database. [force] marks it even
  /// when nothing counts as unread here: a message that arrived while the
  /// chat was open is shown at once without ever being counted.
  void markRead(String id, {bool force = false}) {
    final c = byId(id);
    if (c == null || (c.unread == 0 && !force)) return;
    _update(id, (c) => c.copyWith(unread: 0));
    ref.read(dbSyncProvider).markConversationRead(id, c.asId);
  }

  /// Deleted on the viewer's side, on all their phones. The thread is
  /// kept (empty) so a new message, or messaging them again, reopens it.
  void delete(String id) {
    final c = byId(id);
    if (c == null) return;
    _update(id, (c) => c.copyWith(messages: [], unread: 0, deleted: true));
    ref.read(dbSyncProvider).clearConversation(id, c.asId);
  }

  void send(String id, String text, {String? replyTo}) {
    final messageId = newMessageId();
    ref
        .read(dbSyncProvider)
        .sendMessage(id, byId(id)?.asId, text, id: messageId, replyTo: replyTo);
    _update(
      id,
      (c) => c.copyWith(
        unread: 0,
        updated: 'now',
        messages: [
          ...c.messages,
          Message(
            id: messageId,
            fromMe: true,
            text: text,
            time: 'now',
            replyTo: replyTo,
          ),
        ],
      ),
    );
  }

  /// Takes back [messageId], which the viewer sent, for everyone.
  void unsend(String messageId) {
    unsent(messageId);
    ref.read(dbSyncProvider).unsendMessage(messageId);
  }

  /// [messageId] was unsent (here or by the other side).
  void unsent(String messageId) => state = [
    for (final c in state)
      c.messages.any((m) => m.id == messageId)
          ? c.copyWith(
              messages: [
                for (final m in c.messages)
                  m.id == messageId ? m.asUnsent() : m,
              ],
            )
          : c,
  ];

  /// Deletes [messageId] from the viewer's side only.
  void hide(String id, String messageId) {
    _update(
      id,
      (c) => c.copyWith(
        messages: [
          for (final m in c.messages)
            if (m.id != messageId) m,
        ],
      ),
    );
    ref.read(dbSyncProvider).hideMessage(messageId);
  }

  /// Returns the existing thread with [withId] about the same thing, or
  /// starts a new one at the top of the inbox.
  String start(
    String withId,
    ThreadContext context, {
    Media? media,
    String? asId,
  }) {
    final existing = state
        .where(
          (c) =>
              c.withId == withId &&
              c.asId == asId &&
              (c.context.refId == context.refId ||
                  context.kind == ThreadKind.project &&
                      c.context.detail == context.detail),
        )
        .firstOrNull;
    if (existing != null) return existing.id;
    final c = Conversation(
      id: 'c-$withId-${state.length}',
      withId: withId,
      updated: 'now',
      context: context,
      media: media,
      asId: asId,
      orgOwned: ref.read(catalogProvider).isOrg(withId),
      messages: const [],
    );
    state = [c, ...state];
    ref.read(dbSyncProvider).startConversation(c.id, withId, c);
    return c.id;
  }

  Conversation? byId(String id) =>
      state.where((c) => ref.read(dbSyncProvider).same(c.id, id)).firstOrNull;

  /// A message that just arrived live. False when this phone doesn't have
  /// its chat yet.
  bool receive(Map<String, dynamic> m) {
    final c = byId(m['conversation_id'] as String? ?? '');
    if (c == null) return false;
    if (c.messages.any((x) => x.id == m['id'])) return true;
    final me = ref.read(personalProvider)?.personId;
    final fromMe = c.asId == null
        ? m['sender_id'] == me && m['as_house_id'] == null
        : m['as_house_id'] == c.asId;
    final media = ChatMedia.fromJson(m['media']);
    var text = m['body'] as String? ?? '';
    // Without a caption, the text is only for older versions of the app.
    if (media != null && text == media.placeholder) text = '';
    // Sent from this phone: it's already on screen.
    if (fromMe && media == null && c.messages.lastOrNull?.text == text) {
      return true;
    }
    final at = DateTime.tryParse(m['created_at'] as String? ?? '');
    final updated = c.copyWith(
      unread: fromMe ? c.unread : c.unread + 1,
      updated: 'now',
      messages: [
        ...c.messages,
        Message(
          id: m['id'] as String,
          fromMe: fromMe,
          text: text,
          time: at == null ? 'now' : PersonalRepository.clock(at),
          replyTo: m['reply_to'] as String?,
          media: media,
        ),
      ],
    );
    // The chat moves to the top of the inbox.
    state = [
      updated,
      for (final x in state)
        if (!identical(x, c)) x,
    ];
    return true;
  }

  void _update(String id, Conversation Function(Conversation) f) => state = [
    for (final c in state) ref.read(dbSyncProvider).same(c.id, id) ? f(c) : c,
  ];
}

/// Whose conversations the Inbox shows: 'self', a house id or 'all'.
/// Follows the identity the viewer is acting as until they pick.
class InboxWho extends Notifier<String> {
  @override
  String build() => ref.watch(actingProvider);
  void set(String v) => state = v;
}

/// A message as one line: something shared reads as what it is.
String previewOf(String text) {
  final shared = Paths.shared(text);
  if (shared == null) return text;
  return switch (shared.path.split('/')[1]) {
    'post' => 'Shared a post',
    'person' || 'org' => 'Shared a profile',
    'project' => 'Shared a project',
    'opportunity' => 'Shared a role',
    _ => 'Shared an event',
  };
}

/// A message id made on the phone, like the database's own.
String newMessageId() {
  final r = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

final inboxWhoProvider = NotifierProvider<InboxWho, String>(InboxWho.new);

final conversationsProvider =
    NotifierProvider<Conversations, List<Conversation>>(Conversations.new);

/// Muted threads still arrive but don't count towards the badge.
class _MutedNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => ref.watch(personalProvider)?.muted ?? const {};
  void toggle(String id) {
    final on = !state.contains(id);
    state = on ? {...state, id} : ({...state}..remove(id));
    final asId = ref.read(conversationsProvider.notifier).byId(id)?.asId;
    ref.read(dbSyncProvider).muteConversation(id, asId, on);
  }
}

final mutedProvider = NotifierProvider<_MutedNotifier, Set<String>>(
  _MutedNotifier.new,
);

/// People and houses the viewer has blocked. Their threads close for both
/// sides; history stays for reports.
class _BlockedNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => ref.watch(personalProvider)?.blocked ?? const {};
  void block(String id) {
    state = {...state, id};
    ref.read(dbSyncProvider).block(id, true);
  }

  void unblock(String id) {
    state = {...state}..remove(id);
    ref.read(dbSyncProvider).block(id, false);
  }
}

final blockedProvider = NotifierProvider<_BlockedNotifier, Set<String>>(
  _BlockedNotifier.new,
);

/// Threads whose quick reply has been used, so the button goes away.
class _RepliedNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};
  void add(String id) => state = {...state, id};
}

final quickRepliedProvider = NotifierProvider<_RepliedNotifier, Set<String>>(
  _RepliedNotifier.new,
);

/// Interest received on the viewer's roles that still needs a decision.
/// "Not now" and "Message" both take it off the list; the person isn't told.
class InterestsReceived extends Notifier<List<Interest>> {
  @override
  List<Interest> build() =>
      ref.watch(personalProvider)?.interestsReceived ??
      Sample.interestsReceived;

  void dismiss(String id) => state = [
    for (final i in state)
      if (i.id != id) i,
  ];
}

final interestsReceivedProvider =
    NotifierProvider<InterestsReceived, List<Interest>>(InterestsReceived.new);

/// How the viewer sorted each interest: 'messaged', 'notNow' or new (absent).
/// Interest stays on record either way.
class InterestReview extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() =>
      ref.watch(personalProvider)?.interestReview ?? const {};

  void set(String id, String? status) {
    state = status == null ? ({...state}..remove(id)) : {...state, id: status};
    ref.read(dbSyncProvider).reviewInterest(id, status);
  }
}

final interestReviewProvider =
    NotifierProvider<InterestReview, Map<String, String>>(InterestReview.new);

/// Tab bar badge: unread threads plus interest waiting for review.
final inboxBadgeProvider = Provider<int>((ref) {
  final muted = ref.watch(mutedProvider);
  return ref
          .watch(conversationsProvider)
          .where((c) => c.unread > 0 && !muted.contains(c.id))
          .length +
      [
            // Interest is received by whoever the viewer is acting as.
            ...ref.watch(actingProvider) == 'self'
                ? ref.watch(interestsReceivedProvider)
                : [
                    for (final i in ref.watch(houseInterestsProvider))
                      if (ref
                              .watch(catalogProvider)
                              .opportunity(i.opportunityId)
                              .orgId ==
                          ref.watch(actingProvider))
                        i,
                  ],
          ]
          .where((i) => !ref.watch(interestReviewProvider).containsKey(i.id))
          .length;
});

/// What a photo, video or document being made ready can report, and what
/// stops it.
class _PrepareStep {
  const _PrepareStep({
    required this.cancel,
    required this.still,
    required this.started,
    required this.progress,
  });

  final SendCancel cancel;

  /// A video's still, before it's made smaller.
  final void Function(PreparedMedia still) still;

  /// Its turn to be made smaller has come.
  final void Function() started;

  /// How far making it smaller has got (0 to 1).
  final void Function(double done) progress;
}
