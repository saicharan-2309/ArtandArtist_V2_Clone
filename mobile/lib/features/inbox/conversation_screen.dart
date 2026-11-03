import '../../data/e2e/contacts.dart';
import '../e2e/security_code.dart';
import '../../data/personal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/stars.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../shared/report_sheet.dart';
import '../../data/house.dart';
import '../house/identity_sheet.dart';
import 'inbox_data.dart';
import 'shared_card.dart';

class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final _field = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _field.addListener(() => setState(() {}));
    // Opening a thread reads it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(conversationsProvider.notifier).markRead(widget.id);
    });
  }

  @override
  void dispose() {
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    final text = _field.text.trim();
    if (text.isEmpty) return;
    ref.read(conversationsProvider.notifier).send(widget.id, text);
    _field.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(conversationsProvider);
    final c = ref.read(conversationsProvider.notifier).byId(widget.id);
    // A message arriving while the chat is open is read.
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
    final catalog = ref.watch(catalogProvider);
    final signedIn = ref.watch(personalProvider) != null;
    final isOrg = catalog.isOrg(c.withId);
    final name = catalog.ownerName(c.withId);
    final subtitle = isOrg ? 'Production team' : catalog.person(c.withId).role;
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
                  const BackBtn(),
                  Expanded(
                    child: Pressable(
                      semanticLabel: 'Open profile for $name',
                      onTap: () => context.openParty(ref, c.withId),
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
                              if (isOrg && catalog.org(c.withId).verified) ...[
                                const SizedBox(width: 4),
                                const VerifiedBadge(),
                              ],
                            ],
                          ),
                          Text(subtitle, style: AppText.meta),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  PartyAvatar(c.withId, size: 36),
                  const SizedBox(width: 4),
                  IconBtn(
                    LucideIcons.ellipsis,
                    label: 'Conversation options',
                    onTap: () => _options(context, c, name),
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
                  if (signedIn)
                    _EncryptionNote(
                      c.messages.isEmpty || c.messages.first.encrypted
                          ? 'Messages are end-to-end encrypted. No one outside this chat, not even Art and Artist, can read them.'
                          : 'Earlier messages in this chat aren’t end-to-end encrypted.',
                    ),
                  for (final (i, m) in c.messages.indexed) ...[
                    if (signedIn &&
                        i > 0 &&
                        m.encrypted &&
                        !c.messages[i - 1].encrypted)
                      const _EncryptionNote(
                        'Messages from here on are end-to-end encrypted.',
                      )
                    else if (i > 0)
                      // Closer together within one person's run.
                      SizedBox(
                        height: c.messages[i - 1].fromMe == m.fromMe ? 4 : 12,
                      ),
                    _Bubble(
                      m,
                      c.withId,
                      // Their photo once, by the last of a run of theirs.
                      last:
                          i == c.messages.length - 1 ||
                          c.messages[i + 1].fromMe != m.fromMe,
                    ),
                  ],
                  // Their key changed since this phone first saw it.
                  if (signedIn && !isOrg && ContactKeys.changed(c.withId))
                    Pressable(
                      onTap: () async {
                        await showSecurityCodeSheet(
                          context,
                          personId: c.withId,
                          name: name,
                        );
                        if (mounted) setState(() {});
                      },
                      child: _EncryptionNote(
                        '${name.split(' ').first}\u2019s security code changed. This happens when they get a new phone without restoring a backup. Tap to compare codes.',
                      ),
                    ),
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
              _Composer(
                field: _field,
                name: name,
                onSend: _field.text.trim().isEmpty ? null : _send,
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _options(BuildContext context, Conversation c, String name) {
    final muted = ref.read(mutedProvider).contains(c.id);
    showAppSheet<void>(
      context,
      title: '',
      builder: (sheet) => Group(
        children: [
          GroupRow(
            icon: muted ? LucideIcons.bell : LucideIcons.bellOff,
            label: muted ? 'Unmute conversation' : 'Mute conversation',
            onTap: () {
              ref.read(mutedProvider.notifier).toggle(c.id);
              Navigator.pop(sheet);
              showToast(context, muted ? 'Unmuted' : 'Muted');
            },
          ),
          if (ref.read(personalProvider) != null &&
              !ref.read(catalogProvider).isOrg(c.withId))
            GroupRow(
              icon: LucideIcons.lock,
              label: 'Encryption',
              onTap: () {
                Navigator.pop(sheet);
                showSecurityCodeSheet(context, personId: c.withId, name: name);
              },
            ),
          GroupRow(
            icon: LucideIcons.user,
            label: 'View profile',
            onTap: () {
              Navigator.pop(sheet);
              context.openParty(ref, c.withId);
            },
          ),
          GroupRow(
            icon: LucideIcons.flag,
            label: 'Report $name',
            onTap: () {
              Navigator.pop(sheet);
              showReportSheet(
                context,
                subject: name,
                partyId: c.withId,
                conversationId: c.id,
              );
            },
          ),
          GroupRow(
            icon: LucideIcons.ban,
            label: 'Block $name',
            danger: true,
            onTap: () {
              Navigator.pop(sheet);
              showBlockSheet(context, ref, id: c.withId);
            },
          ),
        ],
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

class _Bubble extends StatelessWidget {
  const _Bubble(this.m, this.withId, {required this.last});

  final Message m;
  final String withId;

  /// The last of a run from the same side: their photo goes beside it.
  final bool last;

  static const _avatar = 28.0;

  @override
  Widget build(BuildContext context) {
    final shared = Paths.shared(m.text);
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: (MediaQuery.sizeOf(context).width - 40) * 0.8,
      ),
      child: shared != null
          ? SharedCard(path: shared.path, label: shared.label)
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: m.fromMe ? AppColors.action : AppColors.fill,
                borderRadius: BorderRadius.circular(AppRadii.l),
              ),
              child: Text(
                m.text,
                style: TextStyle(
                  fontSize: 17,
                  height: 1.38,
                  color: m.fromMe ? Colors.white : AppColors.text,
                ),
              ),
            ),
    );

    if (m.fromMe) {
      return Align(alignment: Alignment.centerRight, child: bubble);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        last
            ? ExcludeSemantics(child: PartyAvatar(withId, size: _avatar))
            : const SizedBox(width: _avatar),
        const SizedBox(width: 8),
        Flexible(child: bubble),
      ],
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.field,
    required this.name,
    required this.onSend,
  });

  final TextEditingController field;
  final String name;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 44,
              child: TextField(
                controller: field,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend?.call(),
                style: const TextStyle(fontSize: 17),
                decoration: InputDecoration(
                  hintText: 'Message',
                  hintStyle: TextStyle(color: AppColors.text3),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                  filled: true,
                  fillColor: AppColors.bg,
                  enabledBorder: _border(AppColors.fillStrong),
                  focusedBorder: _border(AppColors.accent),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            enabled: onSend != null,
            label: 'Send message',
            child: GestureDetector(
              onTap: onSend,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: onSend == null ? 0.3 : 1,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.action,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.arrowUp,
                    size: 20,
                    color: Colors.white,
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
    borderRadius: BorderRadius.circular(AppRadii.pill),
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

/// A centred line about encryption, with a lock.
class _EncryptionNote extends StatelessWidget {
  const _EncryptionNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(LucideIcons.lock, size: 13, color: AppColors.text2),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: AppColors.text2,
            ),
          ),
        ),
      ],
    ),
  );
}
