import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../shared/report_sheet.dart';
import 'inbox_data.dart';

/// What can be done with a chat: from a long press in the inbox or the
/// chat's own menu. [onDeleted] runs after the chat is deleted (the open
/// chat closes).
Future<void> showConversationOptions(
  BuildContext context,
  WidgetRef ref,
  Conversation c, {
  VoidCallback? onDeleted,
}) {
  final name = ref.read(catalogProvider).ownerName(c.withId);
  final muted = ref.read(mutedProvider).contains(c.id);
  final blocked = ref.read(blockedProvider).contains(c.withId);
  final convos = ref.read(conversationsProvider.notifier);
  return showAppSheet<void>(
    context,
    title: name,
    builder: (sheet) => Group(
      children: [
        if (c.unread > 0)
          GroupRow(
            icon: LucideIcons.checkCheck,
            label: 'Mark as read',
            onTap: () {
              convos.markRead(c.id);
              Navigator.pop(sheet);
            },
          ),
        GroupRow(
          icon: muted ? LucideIcons.bell : LucideIcons.bellOff,
          label: muted ? 'Unmute conversation' : 'Mute conversation',
          onTap: () {
            ref.read(mutedProvider.notifier).toggle(c.id);
            Navigator.pop(sheet);
            showToast(context, muted ? 'Unmuted' : 'Muted');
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
          label: blocked ? 'Unblock $name' : 'Block $name',
          danger: !blocked,
          onTap: () {
            Navigator.pop(sheet);
            if (blocked) {
              ref.read(blockedProvider.notifier).unblock(c.withId);
              showToast(context, '$name unblocked');
            } else {
              showBlockSheet(context, ref, id: c.withId);
            }
          },
        ),
        GroupRow(
          icon: LucideIcons.trash2,
          label: 'Delete chat',
          danger: true,
          onTap: () async {
            Navigator.pop(sheet);
            if (await _confirmDelete(context, name) != true) return;
            convos.delete(c.id);
            onDeleted?.call();
            if (context.mounted) showToast(context, 'Chat deleted');
          },
        ),
      ],
    ),
  );
}

Future<bool?> _confirmDelete(
  BuildContext context,
  String name,
) => showAppSheet<bool>(
  context,
  title: 'Delete this chat?',
  builder: (sheet) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Its messages are removed from your inbox on all your phones. ${name.split(' ').first} keeps their copy, and a new message from them starts the chat again.',
        style: AppText.body,
      ),
      const SizedBox(height: 18),
      AppButton(
        'Delete chat',
        size: ButtonSize.l,
        variant: ButtonVariant.solidDanger,
        onTap: () => Navigator.pop(sheet, true),
      ),
      const SizedBox(height: 8),
      AppButton(
        'Cancel',
        size: ButtonSize.l,
        variant: ButtonVariant.plain,
        onTap: () => Navigator.pop(sheet, false),
      ),
    ],
  ),
);
