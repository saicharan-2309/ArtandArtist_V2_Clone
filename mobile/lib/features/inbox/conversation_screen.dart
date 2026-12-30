import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/online.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/emoji_sheet.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/stars.dart';
import '../../data/catalog.dart';
import '../../data/chat_media.dart';
import '../../data/models.dart';
import '../../data/house.dart';
import '../../data/personal.dart';
import '../../data/presence.dart';
import '../../data/sync.dart';
import '../house/identity_sheet.dart';
import 'chat_media_view.dart';
import 'voice_composer.dart';
import 'conversation_options.dart';
import 'inbox_data.dart';
import 'shared_card.dart';
import '../../core/widgets/key_tap.dart';

class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen(this.id, {this.pane = false, super.key});

  final String id;

  /// Shown beside the chat list on a desktop: Back closes the chat and
  /// shows the list.
  final bool pane;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final _field = TextEditingController();
  final _scroll = ScrollController();

  /// Messages on screen at the last build; -1 before the first.
  int _shown = -1;

  /// The message being replied to.
  Message? _replying;

  /// Each message's place, to jump to the one a reply quotes.
  final _keys = <String, GlobalKey>{};
  GlobalKey _keyFor(String id) => _keys[id] ??= GlobalKey();

  @override
  void initState() {
    super.initState();
    _field.addListener(() {
      setState(() {});
      _typing?.changed(_field.text);
    });
    // Opening a thread reads it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(conversationsProvider.notifier).markRead(widget.id);
    });
    final c = ref.read(conversationsProvider.notifier).byId(widget.id);
    final me = ref.read(personalProvider)?.personId;
    if (c != null && me != null) {
      _typing = ChatTyping(
        chat: ref.read(dbSyncProvider).realId(widget.id),
        side: c.asId ?? me,
        onTheirs: (on) {
          if (mounted && on != _theyType) setState(() => _theyType = on);
        },
      );
    }
  }

  /// Tells the chat when this person types, and hears the other side.
  ChatTyping? _typing;

  /// Someone on the other side is typing.
  bool _theyType = false;

  @override
  void dispose() {
    _flashOff?.cancel();
    _typing?.dispose();
    _field.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The newest message from them that this open chat has marked read.
  String? _lastRead;

  bool _checking = false;

  /// Offline the message stays in the box, rather than showing as sent.
  Future<void> _send() async {
    final text = _field.text.trim();
    if (text.isEmpty || _checking) return;
    _checking = true;
    final connected = await online();
    _checking = false;
    if (!mounted) return;
    if (!connected) {
      return showToast(context, "You're offline. Your message is still here.");
    }
    ref
        .read(conversationsProvider.notifier)
        .send(widget.id, text, replyTo: _replying?.id);
    _typing?.done();
    _field.clear();
    if (_replying != null) setState(() => _replying = null);
  }

  final _focus = FocusNode();

  /// A voice clip is being recorded (the message bar is the recorder).
  bool _recording = false;

  void _voiceDone(String? reason) {
    if (!mounted) return;
    setState(() => _recording = false);
    if (reason != null) showToast(context, reason);
  }

  Future<void> _startVoice() async {
    if (!await online()) {
      if (mounted) {
        showToast(context, "You're offline. Try again when you're connected.");
      }
      return;
    }
    _focus.unfocus();
    if (mounted) setState(() => _recording = true);
  }

  void _sendVoice(XFile file, String? path, int seconds) {
    ref
        .read(conversationsProvider.notifier)
        .sendAudio(
          widget.id,
          file,
          path: path,
          seconds: seconds,
          replyTo: _replying?.id,
        );
    if (_replying != null) _replying = null;
    setState(() => _recording = false);
  }

  /// Photos or a document: which to send. (Videos aren't sent for now:
  /// they took too long to arrive. Ones already sent still play.)
  Future<void> _attach() async {
    final pick = await showAppSheet<String>(
      context,
      title: 'Send',
      scrolls: false,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetAction(
            icon: LucideIcons.camera,
            label: 'Camera',
            detail: 'Take a photo now',
            onTap: () => Navigator.pop(sheet, 'camera'),
          ),
          SheetAction(
            icon: LucideIcons.image,
            label: 'Photos',
            detail: 'Up to 10 at a time',
            onTap: () => Navigator.pop(sheet, 'media'),
          ),
          SheetAction(
            icon: LucideIcons.fileText,
            label: 'Document',
            detail: 'PDF, Word, Excel, PowerPoint or text, up to 50 MB',
            onTap: () => Navigator.pop(sheet, 'file'),
          ),
        ],
      ),
    );
    if (!mounted || pick == null) return;
    return switch (pick) {
      'file' => _attachDocuments(),
      'camera' => _attachCamera(),
      _ => _attachMedia(),
    };
  }

  /// Documents (up to 10), each sent as its own message.
  Future<void> _attachDocuments() async {
    if (!await online()) {
      if (mounted) {
        showToast(context, "You're offline. Try again when you're connected.");
      }
      return;
    }
    final List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: documentTypes.keys.toList(),
      );
    } on Exception {
      if (mounted) showToast(context, "Couldn't open your files.");
      return;
    }
    if (picked.isEmpty || !mounted) return;
    final convos = ref.read(conversationsProvider.notifier);
    for (final f in picked.take(10)) {
      convos.sendDocument(
        widget.id,
        f.xFile,
        name: f.name,
        path: f.path,
        replyTo: _replying?.id,
      );
    }
    if (_replying != null) setState(() => _replying = null);
  }

  /// A photo taken now with the camera, sent as its own message.
  Future<void> _attachCamera() async {
    if (!await online()) {
      if (mounted) {
        showToast(context, "You're offline. Try again when you're connected.");
      }
      return;
    }
    final XFile? shot;
    try {
      shot = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 90,
      );
    } on Exception {
      if (mounted) {
        showToast(context, "Couldn't open the camera. Allow it in Settings.");
      }
      return;
    }
    if (shot == null || !mounted) return;
    ref
        .read(conversationsProvider.notifier)
        .sendMedia(widget.id, shot, video: false, replyTo: _replying?.id);
    if (_replying != null) setState(() => _replying = null);
  }

  /// Photos from the gallery (up to 10), each sent as its own message.
  Future<void> _attachMedia() async {
    if (!await online()) {
      if (mounted) {
        showToast(context, "You're offline. Try again when you're connected.");
      }
      return;
    }
    final List<XFile> picked;
    try {
      // Large photos are brought down on the way in; they're made smaller
      // again (and stripped of location) before they're sent.
      picked = await ImagePicker().pickMultiImage(
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 90,
        limit: 10,
      );
    } on Exception {
      if (mounted) showToast(context, "Couldn't open your photos.");
      return;
    }
    if (picked.isEmpty || !mounted) return;
    final convos = ref.read(conversationsProvider.notifier);
    for (final f in picked) {
      convos.sendMedia(widget.id, f, video: false, replyTo: _replying?.id);
    }
    if (_replying != null) setState(() => _replying = null);
  }

  /// Puts a chosen emoji into the message at the cursor.
  Future<void> _addEmoji() async {
    _focus.unfocus();
    final emoji = await pickEmoji(context);
    if (emoji == null || !mounted) return;
    final v = _field.value;
    final at = v.selection.isValid ? v.selection.start : v.text.length;
    final end = v.selection.isValid ? v.selection.end : v.text.length;
    final text = v.text.replaceRange(at, end, emoji);
    _field.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: at + emoji.length),
    );
    _focus.requestFocus();
  }

  void _replyTo(Message m) {
    setState(() => _replying = m);
    _focus.requestFocus();
  }

  /// The message a quote was tapped for, lit up for a moment.
  String? _flash;
  Timer? _flashOff;

  /// Scrolls to [id] (what a reply quotes) and lights it up, if it's still
  /// in the chat.
  Future<void> _show(String id) async {
    final messages =
        ref.read(conversationsProvider.notifier).byId(widget.id)?.messages ??
        const <Message>[];
    if (!messages.any((m) => m.id == id) || !_scroll.hasClients) return;
    // Only messages near the screen are built; step up (quotes are of older
    // messages) until it is, then bring it into view.
    for (var i = 0; i < 60 && _keys[id]?.currentContext == null; i++) {
      final p = _scroll.position;
      if (p.pixels <= p.minScrollExtent) break;
      _scroll.jumpTo(
        (p.pixels - p.viewportDimension).clamp(
          p.minScrollExtent,
          p.maxScrollExtent,
        ),
      );
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final at = _keys[id]?.currentContext;
    if (at == null || !at.mounted) return;
    setState(() => _flash = id);
    _flashOff?.cancel();
    _flashOff = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _flash = null);
    });
    await Scrollable.ensureVisible(
      at,
      alignment: 0.4,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  /// Reply, copy, unsend (their own) or delete for themselves.
  void _messageOptions(Message m, String name) {
    final convos = ref.read(conversationsProvider.notifier);
    showAppSheet<void>(
      context,
      title: '',
      builder: (sheet) => Group(
        children: [
          if (!m.unsent) ...[
            GroupRow(
              icon: LucideIcons.reply,
              label: 'Reply',
              onTap: () {
                Navigator.pop(sheet);
                _replyTo(m);
              },
            ),
            if (m.text.isNotEmpty)
              GroupRow(
                icon: LucideIcons.copy,
                label: 'Copy',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: m.text));
                  Navigator.pop(sheet);
                  showToast(context, 'Copied');
                },
              ),
          ],
          if (m.fromMe && !m.unsent)
            GroupRow(
              icon: LucideIcons.undo2,
              label: 'Unsend',
              danger: true,
              onTap: () async {
                Navigator.pop(sheet);
                final sure = await showAppSheet<bool>(
                  context,
                  title: 'Unsend this message?',
                  builder: (s) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        "It's removed for everyone in this chat. ${name.split(' ').first} sees that a message was unsent.",
                        style: AppText.body,
                      ),
                      const SizedBox(height: 18),
                      AppButton(
                        'Unsend',
                        size: ButtonSize.l,
                        variant: ButtonVariant.solidDanger,
                        onTap: () => Navigator.pop(s, true),
                      ),
                      const SizedBox(height: 8),
                      AppButton(
                        'Cancel',
                        size: ButtonSize.l,
                        variant: ButtonVariant.plain,
                        onTap: () => Navigator.pop(s, false),
                      ),
                    ],
                  ),
                );
                if (sure != true) return;
                convos.unsend(m.id);
                if (_replying?.id == m.id) setState(() => _replying = null);
              },
            ),
          GroupRow(
            icon: LucideIcons.trash2,
            label: 'Delete for me',
            danger: true,
            onTap: () {
              Navigator.pop(sheet);
              convos.hide(widget.id, m.id);
              if (_replying?.id == m.id) setState(() => _replying = null);
              showToast(context, 'Deleted for you');
            },
          ),
        ],
      ),
    );
  }

  /// To the newest message: at once on opening, smoothly after that.
  void _toLatest({required bool animate}) {
    if (!mounted || !_scroll.hasClients) return;
    final end = _scroll.position.maxScrollExtent;
    if (animate) {
      _scroll.animateTo(
        end,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _scroll.jumpTo(end);
      // Cards and photos can settle a frame later.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(conversationsProvider);
    final c = ref.read(conversationsProvider.notifier).byId(widget.id);
    // A message arriving while the chat is open is read, here and in the
    // database (it may arrive without ever counting as unread).
    final last = c?.messages.lastOrNull;
    if (last != null && !last.fromMe && last.id != _lastRead) {
      final first = _lastRead == null;
      _lastRead = last.id;
      if (!first && _theyType) {
        _theyType = false;
        _typing?.stopped();
      }
      if (!first) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ref
                .read(conversationsProvider.notifier)
                .markRead(widget.id, force: true);
          }
        });
      }
    }
    if (c != null && c.unread > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(conversationsProvider.notifier).markRead(widget.id);
        }
      });
    }
    if (c == null) {
      return const PageScaffold(
        body: Center(
          child: Text('Conversation unavailable', style: AppText.sectionTitle),
        ),
      );
    }
    // Opens on the newest message, and follows new ones while the person
    // is at the bottom (or just sent one); scrolled up, it stays put.
    if (c.messages.length != _shown) {
      final opening = _shown < 0;
      final atEnd = !_scroll.hasClients || _scroll.position.extentAfter < 200;
      final mine = c.messages.lastOrNull?.fromMe ?? false;
      _shown = c.messages.length;
      if (opening || atEnd || mine) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _toLatest(animate: !opening),
        );
      }
    }
    final catalog = ref.watch(catalogProvider);
    final isOrg = catalog.isOrg(c.withId);
    final name = catalog.ownerName(c.withId);
    final online =
        !isOrg && (ref.watch(onlineProvider(c.withId)).value ?? false);
    final subtitle = _theyType
        ? 'typing…'
        : online
        ? 'Online'
        : isOrg
        ? 'Production team'
        : catalog.person(c.withId).role;
    final blocked = ref.watch(blockedProvider).contains(c.withId);
    final acting = ref.watch(actingProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(8, 4, 12, 10),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.line)),
              ),
              child: Row(
                children: [
                  BackBtn(
                    onBack: widget.pane ? () => context.go('/inbox') : null,
                  ),
                  Expanded(
                    child: Pressable(
                      semanticLabel: 'Open profile for $name',
                      onTap: () => context.openParty(ref, c.withId),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Center(
                          heightFactor: 1,
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                  if (isOrg &&
                                      catalog.org(c.withId).verified) ...[
                                    const SizedBox(width: 4),
                                    const VerifiedBadge(),
                                  ],
                                ],
                              ),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _theyType || online
                                    ? AppText.meta.copyWith(
                                        color: AppColors.available,
                                      )
                                    : AppText.meta,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  PartyAvatar(c.withId, size: 36),
                  const SizedBox(width: 4),
                  IconBtn(
                    LucideIcons.ellipsis,
                    label: 'Conversation options',
                    onTap: () => showConversationOptions(
                      context,
                      ref,
                      c,
                      onDeleted: () {
                        if (mounted) Navigator.of(this.context).maybePop();
                      },
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  16,
                  AppSpace.gutter,
                  16,
                ),
                children: [
                  _ContextCard(c, name),
                  const SizedBox(height: 24),
                  for (final (i, m) in c.messages.indexed) ...[
                    if (i > 0)
                      // Closer together within one person's run.
                      SizedBox(
                        height: c.messages[i - 1].fromMe == m.fromMe ? 4 : 12,
                      ),
                    _Bubble(
                      m,
                      c.withId,
                      onMedia: m.media == null
                          ? null
                          : () => openChatMedia(
                              context,
                              m.media!,
                              title: m.fromMe ? 'You' : name,
                            ),
                      onCancel: () => ref
                          .read(conversationsProvider.notifier)
                          .cancelSend(m.id),
                      onRetry: () =>
                          ref.read(conversationsProvider.notifier).retry(m.id),
                      onDelete: () => ref
                          .read(conversationsProvider.notifier)
                          .discardUnsent(m.id),
                      key: _keyFor(m.id),
                      highlighted: _flash == m.id,
                      // Their photo once, by the last of a run of theirs.
                      last:
                          i == c.messages.length - 1 ||
                          c.messages[i + 1].fromMe != m.fromMe,
                      quote: m.replyTo == null
                          ? null
                          : _Quoted.of(
                              c.messages
                                  .where((x) => x.id == m.replyTo)
                                  .firstOrNull,
                              name,
                            ),
                      onQuoteTap: m.replyTo == null
                          ? null
                          : () => _show(m.replyTo!),
                      onReply: m.unsent ? null : () => _replyTo(m),
                      onLongPress: () => _messageOptions(m, name),
                    ),
                  ],
                  if (c.messages.isEmpty && c.context.refId == 'direct')
                    Text(
                      'Messages go straight to ${isOrg ? name : name.split(' ').first}. About a role or collaboration? Show interest on it instead, and the person who posted it will decide whether to message you.',
                      style: AppText.meta,
                    ),
                ],
              ),
            ),
            if (blocked)
              _BlockedNote(name: name, id: c.withId)
            else if ((c.asId ?? 'self') != acting)
              // The thread belongs to another identity: switch to reply.
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  8,
                  AppSpace.gutter,
                  12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${c.asId != null ? 'This conversation belongs to ${catalog.org(c.asId!).name}.' : 'This is your personal conversation.'} Switch to reply.',
                        style: AppText.meta,
                      ),
                    ),
                    AppButton(
                      c.asId != null
                          ? 'Switch to ${catalog.org(c.asId!).name}'
                          : 'Switch to you',
                      size: ButtonSize.s,
                      variant: ButtonVariant.outline,
                      onTap: () => switchActing(context, ref, c.asId ?? 'self'),
                    ),
                  ],
                ),
              )
            else ...[
              if (ref.watch(membershipsProvider).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    6,
                    AppSpace.gutter,
                    0,
                  ),
                  child: Text(
                    'Replying as ${c.asId != null ? catalog.org(c.asId!).name : 'yourself'}',
                    style: AppText.small,
                  ),
                ),
              if (_replying case final r?)
                _ReplyBar(
                  quoted: _Quoted.of(r, name),
                  onClose: () => setState(() => _replying = null),
                ),
              if (_recording)
                VoiceComposer(onSend: _sendVoice, onCancel: _voiceDone)
              else
                _Composer(
                  field: _field,
                  focus: _focus,
                  name: name,
                  onSend: _field.text.trim().isEmpty ? null : _send,
                  onEmoji: _addEmoji,
                  onVoice: ref.watch(personalProvider) == null
                      ? null
                      : _startVoice,
                  // Signed in only: sample chats have nowhere to send to.
                  onAttach: ref.watch(personalProvider) == null
                      ? null
                      : _attach,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What the thread is about, linking to the role or project
/// (`.convo-context`).
class _ContextCard extends ConsumerWidget {
  const _ContextCard(this.c, this.name);

  final Conversation c;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = c.context.detail.split(' · ');
    final hasRole = parts.length > 1;
    final title = parts.first;
    final meta = hasRole
        ? '${c.context.label} · ${parts.sublist(1).join(' · ')}'
        : '${c.context.label} · $name';
    final catalog = ref.watch(catalogProvider);
    final refId = c.context.refId;
    final project = catalog.projects
        .where((p) => p.title == (hasRole ? parts.last : title))
        .firstOrNull;

    VoidCallback? onTap;
    if (refId != null && catalog.opportunities.any((o) => o.id == refId)) {
      onTap = () => context.push(Paths.opportunity(refId));
    } else if (project != null) {
      onTap = () => context.push(Paths.project(project.id));
    }

    return Pressable(
      scale: 0.98,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.fill,
          borderRadius: BorderRadius.circular(AppRadii.l),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.s),
              child: SizedBox.square(dimension: 48, child: AppPhoto(c.media)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      color: AppColors.text2,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(LucideIcons.chevronRight, size: 18, color: AppColors.text2),
          ],
        ),
      ),
    );
  }
}

/// Who and what a reply quotes; [text] stands in when it's gone.
class _Quoted {
  const _Quoted(this.who, this.text, {this.gone = false});

  final String who;
  final String text;
  final bool gone;

  static _Quoted of(Message? m, String name) => m == null
      ? const _Quoted('', 'Original message deleted', gone: true)
      : _Quoted(
          m.fromMe ? 'You' : name.split(' ').first,
          previewOf(m.line),
          gone: m.unsent,
        );
}

/// The quoted message, inside a reply's bubble or above the composer.
class _QuoteBlock extends StatelessWidget {
  const _QuoteBlock(this.q, {required this.onMine});

  final _Quoted q;

  /// On the viewer's own (filled) bubble.
  final bool onMine;

  @override
  Widget build(BuildContext context) {
    final fg = onMine ? Colors.white : AppColors.text;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: onMine
            ? Colors.white.withValues(alpha: 0.16)
            : AppColors.bg.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppRadii.s),
        border: Border(
          left: BorderSide(
            color: onMine ? Colors.white : AppColors.accent,
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (q.who.isNotEmpty)
            Text(
              q.who,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          Text(
            q.text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              height: 1.3,
              fontStyle: q.gone ? FontStyle.italic : null,
              color: fg.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(
    this.m,
    this.withId, {
    required this.last,
    this.highlighted = false,
    this.quote,
    this.onQuoteTap,
    this.onReply,
    this.onLongPress,
    this.onMedia,
    this.onCancel,
    this.onRetry,
    this.onDelete,
    super.key,
  });

  final Message m;
  final String withId;

  /// Its photo, video or document was tapped.
  final VoidCallback? onMedia;

  /// One being sent: stop it; one not sent: try again, or delete it.
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onDelete;

  /// The last of a run from the same side: their photo goes beside it.
  final bool last;

  /// Just jumped to from a reply's quote.
  final bool highlighted;

  /// What this message replies to.
  final _Quoted? quote;
  final VoidCallback? onQuoteTap;

  /// Swiped right: reply to it. Null for an unsent message.
  final VoidCallback? onReply;
  final VoidCallback? onLongPress;

  static const _avatar = 28.0;

  @override
  Widget build(BuildContext context) {
    final shared = m.unsent ? null : Paths.shared(m.text);
    final quoted = quote == null
        ? null
        : MouseRegion(
            cursor: SystemMouseCursors.click,
            child: TapDetector(
              onTap: onQuoteTap,
              child: _QuoteBlock(quote!, onMine: m.fromMe && shared == null),
            ),
          );
    final Widget content;
    if (m.unsent) {
      content = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.l),
          border: Border.all(color: AppColors.fillStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.ban, size: 15, color: AppColors.text2),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                m.fromMe ? 'You unsent a message' : Message.unsentText,
                style: TextStyle(
                  fontSize: 15,
                  fontStyle: FontStyle.italic,
                  color: AppColors.text2,
                ),
              ),
            ),
          ],
        ),
      );
    } else if (m.media case final media?) {
      content = Column(
        crossAxisAlignment: m.fromMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (quoted != null) ...[
            SizedBox(width: 240, child: quoted),
            const SizedBox(height: 4),
          ],
          ChatMediaTile(
            media,
            onTap: onMedia,
            onCancel: onCancel,
            onRetry: onRetry,
            onDelete: onDelete,
          ),
          if (m.text.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(m.text, style: const TextStyle(fontSize: 17, height: 1.38)),
          ],
        ],
      );
    } else if (shared != null) {
      content = Column(
        crossAxisAlignment: m.fromMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (quoted != null) ...[
            SizedBox(width: 240, child: quoted),
            const SizedBox(height: 4),
          ],
          SharedCard(path: shared.path, label: shared.label),
        ],
      );
    } else {
      content = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: m.fromMe ? AppColors.action : AppColors.fill,
          borderRadius: BorderRadius.circular(AppRadii.l),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (quoted != null) ...[quoted, const SizedBox(height: 6)],
            Text(
              m.text,
              style: TextStyle(
                fontSize: 17,
                height: 1.38,
                color: m.fromMe ? Colors.white : AppColors.text,
              ),
            ),
          ],
        ),
      );
    }
    final bubble = GestureDetector(
      onLongPress: onLongPress,
      // With a mouse, right-click opens the same menu (reply, copy …).
      onSecondaryTap: onLongPress,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width - 40) * 0.8,
        ),
        child: content,
      ),
    );

    final Widget row = m.fromMe
        ? Align(alignment: Alignment.centerRight, child: bubble)
        : Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              last
                  ? ExcludeSemantics(child: PartyAvatar(withId, size: _avatar))
                  : const SizedBox(width: _avatar),
              const SizedBox(width: 8),
              Flexible(child: bubble),
            ],
          );
    // Lit up across the row, then fades, as in WhatsApp.
    final lit = AnimatedContainer(
      duration: Duration(milliseconds: highlighted ? 150 : 600),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: highlighted
            ? AppColors.text.withValues(alpha: 0.12)
            : AppColors.text.withValues(alpha: 0),
        borderRadius: BorderRadius.circular(AppRadii.l),
      ),
      child: row,
    );
    return onReply == null ? lit : _SwipeToReply(onReply: onReply!, child: lit);
  }
}

/// Drag a message right to reply to it, as in WhatsApp.
class _SwipeToReply extends StatefulWidget {
  const _SwipeToReply({required this.onReply, required this.child});

  final VoidCallback onReply;
  final Widget child;

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  double _dx = 0;
  static const _trigger = 56.0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onHorizontalDragUpdate: (d) =>
        setState(() => _dx = (_dx + d.delta.dx).clamp(0, _trigger * 1.3)),
    onHorizontalDragEnd: (_) {
      if (_dx >= _trigger) {
        HapticFeedback.selectionClick();
        widget.onReply();
      }
      setState(() => _dx = 0);
    },
    onHorizontalDragCancel: () => setState(() => _dx = 0),
    child: Stack(
      alignment: Alignment.centerLeft,
      children: [
        Opacity(
          opacity: (_dx / _trigger).clamp(0, 1),
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Icon(LucideIcons.reply, size: 20, color: AppColors.text2),
          ),
        ),
        AnimatedContainer(
          duration: Duration(milliseconds: _dx == 0 ? 180 : 0),
          transform: Matrix4.translationValues(_dx, 0, 0),
          child: widget.child,
        ),
      ],
    ),
  );
}

/// Above the composer while replying: what's being answered, and ✕.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({required this.quoted, required this.onClose});

  final _Quoted quoted;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
    child: Row(
      children: [
        Expanded(
          child: _QuoteBlock(
            _Quoted(
              'Replying to ${quoted.who}',
              quoted.text,
              gone: quoted.gone,
            ),
            onMine: false,
          ),
        ),
        IconBtn(LucideIcons.x, label: 'Cancel reply', onTap: onClose),
      ],
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.field,
    required this.focus,
    required this.name,
    required this.onSend,
    required this.onEmoji,
    this.onVoice,
    this.onAttach,
  });

  final TextEditingController field;
  final FocusNode focus;
  final String name;
  final VoidCallback? onSend;
  final VoidCallback onEmoji;

  /// Record a voice clip; shown in place of send while the box is empty.
  final VoidCallback? onVoice;

  /// Add photos or a document; null where they can't be sent.
  final VoidCallback? onAttach;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(onAttach == null ? 16 : 6, 8, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (onAttach != null)
            IconBtn(
              LucideIcons.paperclip,
              label: 'Send photos or a document',
              onTap: onAttach!,
            ),
          Expanded(
            // One line to start; grows as the message gets longer, up to five
            // lines, then scrolls inside.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: TextField(
                controller: field,
                focusNode: focus,
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 17),
                decoration: InputDecoration(
                  hintText: 'Message',
                  hintStyle: TextStyle(color: AppColors.text3),
                  contentPadding: const EdgeInsets.only(
                    left: 18,
                    right: 4,
                    top: 11,
                    bottom: 11,
                  ),
                  filled: true,
                  fillColor: AppColors.bg,
                  enabledBorder: _border(AppColors.fillStrong),
                  focusedBorder: _border(AppColors.accent),
                  suffixIcon: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: IconBtn(
                      LucideIcons.smile,
                      label: 'Emoji',
                      onTap: onEmoji,
                    ),
                  ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            enabled: onSend != null || onVoice != null,
            label: onSend == null && onVoice != null
                ? 'Record voice message'
                : 'Send message',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: onSend ?? onVoice,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: onSend == null && onVoice == null ? 0.3 : 1,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.action,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      onSend == null && onVoice != null
                          ? LucideIcons.mic
                          : LucideIcons.arrowUp,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static OutlineInputBorder _border(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadii.xl),
    borderSide: BorderSide(color: c),
  );
}

class _BlockedNote extends ConsumerWidget {
  const _BlockedNote({required this.name, required this.id});

  final String name;
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        8,
        AppSpace.gutter,
        12,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'You blocked $name. Messages stay here; neither of you can send more.',
              style: AppText.meta,
            ),
          ),
          AppButton(
            'Unblock',
            size: ButtonSize.s,
            variant: ButtonVariant.outline,
            onTap: () => ref.read(blockedProvider.notifier).unblock(id),
          ),
        ],
      ),
    );
  }
}
