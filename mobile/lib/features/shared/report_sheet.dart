import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/catalog.dart';
import '../../data/saved.dart';
import '../inbox/inbox_data.dart';

const _reasons = [
  'Fake profile or impersonation',
  'Asking for money to apply or audition',
  'Harassment or unsafe behaviour',
  'Misleading role or project',
  'Stolen or misused work',
  'Something else',
];

/// "What's wrong with …?" — pick a reason, then send.
Future<void> showReportSheet(BuildContext context, {required String subject}) =>
    showAppSheet<void>(
      context,
      title: 'Report',
      builder: (_) => _ReportBody(subject: subject, outer: context),
    );

class _ReportBody extends StatefulWidget {
  const _ReportBody({required this.subject, required this.outer});

  final String subject;
  final BuildContext outer;

  @override
  State<_ReportBody> createState() => _ReportBodyState();
}

class _ReportBodyState extends State<_ReportBody> {
  String? _reason;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "What's wrong with ${widget.subject}?",
          style: const TextStyle(fontSize: 15, color: AppColors.text2),
        ),
        const SizedBox(height: 16),
        Group(
          children: [
            for (final r in _reasons)
              GroupRow(
                label: r,
                selected: _reason == r,
                onTap: () => setState(() => _reason = r),
              ),
          ],
        ),
        const SizedBox(height: 16),
        AppButton(
          'Send report',
          size: ButtonSize.l,
          expand: true,
          onTap: _reason == null
              ? null
              : () {
                  Navigator.pop(context);
                  showToast(
                    widget.outer,
                    "Report sent. We'll review it within 24 hours.",
                  );
                },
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
                const Padding(
                  padding: EdgeInsets.fromLTRB(6, 8, 10, 0),
                  child: CircleAvatar(
                    radius: 2,
                    backgroundColor: AppColors.text2,
                  ),
                ),
                Expanded(
                  child: Text(
                    line,
                    style: const TextStyle(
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
  final people = [
    for (final id in const [
      'arjun',
      'meera',
      'rhea',
      'vikram',
      'devika',
      'sameer',
      'ishaan',
      'nandini',
    ])
      catalog.person(id),
  ];
  final url = 'https://artandartist.in$path';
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
            style: const TextStyle(fontSize: 15, color: AppColors.text2),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            itemCount: people.length,
            separatorBuilder: (_, _) => const SizedBox(width: 18),
            itemBuilder: (_, i) {
              final p = people[i];
              return GestureDetector(
                onTap: () {
                  Navigator.pop(sheet);
                  showToast(context, 'Sent to ${p.name}');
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
              );
            },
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
                  showToast(context, 'Link copied to share');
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
  return showAppSheet<void>(
    context,
    title: '',
    builder: (sheet) => Group(
      children: [
        GroupRow(
          icon: LucideIcons.bookmark,
          label: saved ? 'Remove $name from saved' : 'Save $name',
          onTap: () {
            ref.read(savedProvider.notifier).toggle(id);
            Navigator.pop(sheet);
            showToast(context, saved ? 'Removed from saved' : 'Saved');
          },
        ),
        GroupRow(
          icon: LucideIcons.flag,
          label: 'Report $name',
          onTap: () {
            Navigator.pop(sheet);
            showReportSheet(context, subject: name);
          },
        ),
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
