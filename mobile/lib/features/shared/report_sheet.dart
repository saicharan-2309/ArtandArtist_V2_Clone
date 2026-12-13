import '../../data/sync.dart';
import '../inbox/inbox_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/save_button.dart';
import '../../data/catalog.dart';
import '../../data/saved.dart';
import '../../core/widgets/form_bits.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../discover/discover_data.dart';
import '../../shell/desktop.dart' show MouseDrag;
import '../../core/widgets/key_tap.dart';

/// Reasons by what is reported (`UO`, `zO`, `OO`).
const _reasons = [
  'Fake profile or impersonation',
  'Asking for money to apply or audition',
  'Harassment or unsafe behaviour',
  'Misleading role or project',
  'Stolen or misused work',
  'Something else',
];
const _eventReasons = [
  'Asks for money for a role or audition',
  'Not a real event',
  'Misleading price or details',
  'Involves a child',
  'Something else',
];
const _reviewReasons = [
  'Personal attack or harassment',
  'Spoilers not marked',
  'Not about the film',
  'Fake or paid review',
  'Something else',
];

enum ReportKind { other, event, review }

/// "What's wrong with …?" — a reason, optional details, then "Thanks"
/// with Also block (`report`). [partyId] is who can be blocked.
Future<void> showReportSheet(
  BuildContext context, {
  required String subject,
  ReportKind kind = ReportKind.other,
  String? partyId,
  String? conversationId,
  String? itemType,
  String? itemId,
}) => showAppSheet<void>(
  context,
  title: 'Report',
  builder: (_) => _ReportBody(
    subject: subject,
    kind: kind,
    partyId: partyId,
    conversationId: conversationId,
    itemType: itemType,
    itemId: itemId,
    outer: context,
  ),
);

class _ReportBody extends ConsumerStatefulWidget {
  const _ReportBody({
    required this.subject,
    required this.kind,
    required this.partyId,
    required this.outer,
    this.conversationId,
    this.itemType,
    this.itemId,
  });

  /// The exact thing reported ('post', 'review', 'role', 'event',
  /// 'project' and its id; a review's id is its film's), so moderators see
  /// it and can remove it.
  final String? itemType;
  final String? itemId;

  /// A chat being reported: the reporter may share its recent messages,
  /// which Art and Artist can't otherwise read.

  final String subject;
  final ReportKind kind;
  final String? partyId;
  final String? conversationId;
  final BuildContext outer;

  @override
  ConsumerState<_ReportBody> createState() => _ReportBodyState();
}

class _ReportBodyState extends ConsumerState<_ReportBody> {
  String? _reason;
  final _details = TextEditingController();
  bool _shareMessages = true;
  bool _sending = false;

  Future<void> _send() async {
    setState(() => _sending = true);
    final c = ref.read(catalogProvider);
    final party = widget.partyId;
    var details = _details.text.trim();
    final chat = widget.conversationId;
    if (chat != null && _shareMessages) {
      final convo = ref.read(conversationsProvider.notifier).byId(chat);
      final them = c.ownerName(convo?.withId ?? '');
      final recent = [...?convo?.messages.reversed.take(20)].reversed;
      details = [
        if (details.isNotEmpty) details,
        'Shared by the reporter from the chat:',
        for (final m in recent)
          '${m.fromMe ? 'Reporter' : them} (${m.time}): ${m.text}',
      ].join('\n');
    }
    try {
      await ref
          .read(dbSyncProvider)
          .report(
            subject: widget.subject,
            targetType: switch (widget.kind) {
              ReportKind.event => 'event',
              ReportKind.review => 'review',
              ReportKind.other when chat != null => 'conversation',
              ReportKind.other when party != null =>
                c.isOrg(party) ? 'house' : 'person',
              ReportKind.other => 'other',
            },
            targetId: chat ?? party,
            itemType: widget.itemType,
            itemId: widget.itemId,
            reason: _reason!,
            details: details,
          );
      if (mounted) setState(() => _done = true);
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        showToast(
          context,
          "Couldn't send the report. Check your connection and try again.",
        );
      }
    }
  }

  bool _done = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            "Thanks. We'll look at it.",
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            "Art and Artist reviews reports within 24 hours. ${widget.kind == ReportKind.review ? 'The author' : widget.subject} won't be told who reported. If we act, you'll get a notification.",
            style: const TextStyle(fontSize: 16, height: 1.45),
          ),
          const SizedBox(height: 18),
          if (widget.partyId != null) ...[
            AppButton(
              'Also block',
              size: ButtonSize.l,
              variant: ButtonVariant.danger,
              onTap: () {
                Navigator.pop(context);
                showBlockSheet(widget.outer, ref, id: widget.partyId!);
              },
            ),
            const SizedBox(height: 10),
          ],
          AppButton(
            'Done',
            size: ButtonSize.l,
            variant: ButtonVariant.secondary,
            onTap: () => Navigator.pop(context),
          ),
        ],
      );
    }
    final reasons = switch (widget.kind) {
      ReportKind.event => _eventReasons,
      ReportKind.review => _reviewReasons,
      ReportKind.other => _reasons,
    };
    final acting = ref.watch(actingProvider);
    final c = ref.watch(catalogProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "What's wrong with ${widget.subject}?",
          style: TextStyle(fontSize: 15, color: AppColors.text2),
        ),
        if (acting != 'self') ...[
          const SizedBox(height: 6),
          Text(
            'This is a personal action: the report comes from you, ${c.viewer.name.split(' ').first}, not ${c.org(acting).name}.',
            style: AppText.meta,
          ),
        ],
        const SizedBox(height: 16),
        Group(
          children: [
            for (final r in reasons)
              GroupRow(
                label: r,
                selected: _reason == r,
                onTap: () => setState(() => _reason = r),
              ),
          ],
        ),
        if (_reason != null) ...[
          const SizedBox(height: 16),
          const FieldLabel('Details', optional: true),
          AppField(
            controller: _details,
            maxLines: 3,
            minLines: 2,
            hint: 'Anything that helps us check',
          ),
          if (widget.conversationId != null) ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _shareMessages,
              onChanged: (v) => setState(() => _shareMessages = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Include the last 20 messages'),
              subtitle: Text(
                'We don’t read chats, so we see only what you share here.',
                style: AppText.meta,
              ),
            ),
          ],
        ],
        const SizedBox(height: 16),
        AppButton(
          'Send report',
          size: ButtonSize.l,
          expand: true,
          busy: _sending,
          onTap: _reason == null || _sending ? null : _send,
        ),
      ],
    );
  }
}

/// Confirms blocking a person or house.
Future<void> showBlockSheet(
  BuildContext context,
  WidgetRef ref, {
  required String id,
}) {
  final name = ref.read(catalogProvider).ownerName(id);
  return showAppSheet<void>(
    context,
    title: '',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Block $name?',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        for (final line in [
          "You won't see each other's profile, work or roles.",
          "They can't message you or show interest in your roles.",
          'Shared credits stay on both profiles. Credits are a record, not a connection.',
          "They aren't told. You can unblock from their page.",
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(6, 8, 10, 0),
                  child: CircleAvatar(
                    radius: 2,
                    backgroundColor: AppColors.text2,
                  ),
                ),
                Expanded(
                  child: Text(
                    line,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: AppColors.text2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        AppButton(
          'Block',
          size: ButtonSize.l,
          expand: true,
          variant: ButtonVariant.solidDanger,
          onTap: () {
            ref.read(blockedProvider.notifier).block(id);
            Navigator.pop(sheet);
            showToast(context, '$name blocked');
          },
        ),
        const SizedBox(height: 12),
        AppButton(
          'Cancel',
          size: ButtonSize.l,
          expand: true,
          variant: ButtonVariant.outline,
          onTap: () => Navigator.pop(sheet),
        ),
      ],
    ),
  );
}

/// Share to people in your network, copy the link, or hand off to the OS.
Future<void> showShareSheet(
  BuildContext context,
  WidgetRef ref, {
  required String label,
  required String path,
}) {
  final catalog = ref.read(catalogProvider);
  final blocked = ref.read(blockedProvider);
  // People you talk with, then people you follow (`MO`).
  final ids = [
    for (final t in ref.read(conversationsProvider)) t.withId,
    ...ref.read(followingProvider),
  ];
  final people = [
    for (final (i, id) in ids.indexed)
      if (ids.indexOf(id) == i &&
          !blocked.contains(id) &&
          catalog.people.any((p) => p.id == id))
        catalog.person(id),
  ].take(8).toList();
  final url = Paths.web(path);
  return showAppSheet<void>(
    context,
    title: 'Share',
    padding: const EdgeInsets.only(bottom: 16),
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: Text(
            label,
            style: TextStyle(fontSize: 15, color: AppColors.text2),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 86,
          child: MouseDrag(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
              itemCount: people.length,
              separatorBuilder: (_, _) => const SizedBox(width: 18),
              itemBuilder: (_, i) {
                final p = people[i];
                return MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: TapDetector(
                    onTap: () {
                      final convos = ref.read(conversationsProvider.notifier);
                      final id = convos.start(
                        p.id,
                        const ThreadContext(
                          ThreadKind.direct,
                          'Direct',
                          'Direct message',
                          refId: 'direct',
                        ),
                      );
                      convos.send(id, '$label · $url');
                      Navigator.pop(sheet);
                      showToast(context, 'Sent to ${p.name.split(' ').first}');
                    },
                    child: SizedBox(
                      width: 62,
                      child: Column(
                        children: [
                          Avatar(p.photo, size: 52, initials: p.initials),
                          const SizedBox(height: 8),
                          Text(
                            p.name.split(' ').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: Group(
            children: [
              GroupRow(
                icon: LucideIcons.link,
                label: 'Copy link',
                chevron: false,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: url));
                  Navigator.pop(sheet);
                  showToast(context, 'Link copied');
                },
              ),
              GroupRow(
                icon: LucideIcons.send,
                label: 'Share outside Art and Artist',
                chevron: false,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: url));
                  Navigator.pop(sheet);
                  showToast(context, 'Link copied. Paste it into any app.');
                },
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Save / Report / Block for a person or house (`more`).
Future<void> showPartyMoreSheet(
  BuildContext context,
  WidgetRef ref, {
  required String id,
}) {
  final name = ref.read(catalogProvider).ownerName(id);
  final saved = ref.read(savedProvider).contains(id);
  final blocked = ref.read(blockedProvider).contains(id);
  return showAppSheet<void>(
    context,
    title: '',
    builder: (sheet) => Group(
      children: [
        GroupRow(
          icon: LucideIcons.bookmark,
          label: saved ? 'Remove $name from saved' : 'Save $name',
          onTap: () {
            Navigator.pop(sheet);
            toggleSaved(context, ref, id);
          },
        ),
        GroupRow(
          icon: LucideIcons.flag,
          label: 'Report $name',
          onTap: () {
            Navigator.pop(sheet);
            showReportSheet(context, subject: name, partyId: id);
          },
        ),
        if (blocked)
          GroupRow(
            icon: LucideIcons.ban,
            label: 'Unblock $name',
            onTap: () {
              Navigator.pop(sheet);
              ref.read(blockedProvider.notifier).unblock(id);
              showToast(context, '$name unblocked');
            },
          )
        else
          GroupRow(
            icon: LucideIcons.ban,
            label: 'Block $name',
            danger: true,
            onTap: () {
              Navigator.pop(sheet);
              showBlockSheet(context, ref, id: id);
            },
          ),
      ],
    ),
  );
}
