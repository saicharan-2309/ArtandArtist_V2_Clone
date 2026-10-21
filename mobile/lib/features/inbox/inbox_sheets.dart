import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/sample_data.dart';
import '../../data/house.dart';
import 'inbox_data.dart';

/// People interested in the viewer's roles (`reviewInterest`), or in a
/// house's roles when [asId] is the house; [opportunityId] narrows it to
/// one role.
Future<void> showReviewInterestSheet(
  BuildContext context, {
  String? asId,
  String? opportunityId,
}) => showAppSheet<void>(
  context,
  title: 'Interested',
  tall: true,
  builder: (_) =>
      _ReviewInterest(outer: context, asId: asId, opportunityId: opportunityId),
);

class _ReviewInterest extends ConsumerWidget {
  const _ReviewInterest({required this.outer, this.asId, this.opportunityId});

  final BuildContext outer;
  final String? asId;
  final String? opportunityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final blocked = ref.watch(blockedProvider);
    final review = ref.watch(interestReviewProvider);
    final interests =
        [
              ...(asId == null
                  ? ref.watch(interestsReceivedProvider)
                  : [
                      for (final i in ref.watch(houseInterestsProvider))
                        if (c.opportunity(i.opportunityId).orgId == asId) i,
                    ]),
            ]
            .where(
              (i) =>
                  (opportunityId == null || i.opportunityId == opportunityId) &&
                  !blocked.contains(i.personId),
            )
            .toList();
    if (interests.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 40),
        child: Center(
          child: Text(
            'No one yet',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        ),
      );
    }
    final groups = [
      (
        'New',
        [
          for (final i in interests)
            if (review[i.id] == null) i,
        ],
      ),
      (
        'In conversation',
        [
          for (final i in interests)
            if (review[i.id] == 'messaged') i,
        ],
      ),
      (
        'Not now',
        [
          for (final i in interests)
            if (review[i.id] == 'notNow') i,
        ],
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (title, items) in groups)
          if (items.isNotEmpty) ...[
            // "New" is only headed when acting for a house.
            if (title != 'New' || asId != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(title, style: AppText.meta),
              ),
            for (final (n, i) in items.indexed) ...[
              if (n > 0) Divider(height: 1, color: AppColors.line),
              _InterestItem(
                i,
                outer: outer,
                asId: asId,
                showRole: opportunityId == null,
              ),
            ],
          ],
        const SizedBox(height: 24),
        Text(
          '${interests.length} ${interests.length == 1 ? 'person' : 'people'} '
          "interested. People aren't told when you choose Not now.",
          style: AppText.meta.copyWith(fontSize: 14),
        ),
      ],
    );
  }
}

class _InterestItem extends ConsumerWidget {
  const _InterestItem(
    this.i, {
    required this.outer,
    required this.showRole,
    this.asId,
  });

  final Interest i;
  final BuildContext outer;
  final String? asId;
  final bool showRole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final p = catalog.person(i.personId);
    final role = catalog.opportunity(i.opportunityId);
    final status = ref.watch(interestReviewProvider)[i.id];
    final mark = ref.read(interestReviewProvider.notifier).set;
    final chat = ref
        .watch(conversationsProvider)
        .where((t) => t.withId == p.id && t.context.refId == role.id)
        .firstOrNull;

    return Opacity(
      opacity: status == 'notNow' ? 0.6 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Pressable(
              scale: 0.98,
              semanticLabel: '${p.name}, ${p.role}',
              onTap: () {
                Navigator.pop(context);
                outer.push(Paths.person(p.id));
              },
              child: Row(
                children: [
                  PartyAvatar(p.id, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                        Text('${p.role} · ${p.city}', style: _meta),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (showRole) ...[
              const SizedBox(height: 10),
              Text('${role.role} · ${role.project}', style: _meta),
            ],
            if (i.note != null) ...[
              const SizedBox(height: 10),
              Text(i.note!, style: const TextStyle(fontSize: 17, height: 1.45)),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                if (status == 'messaged' && chat != null)
                  AppButton(
                    'Open chat',
                    size: ButtonSize.s,
                    variant: ButtonVariant.secondary,
                    onTap: () {
                      Navigator.pop(context);
                      outer.push(Paths.conversation(chat.id));
                    },
                  )
                else
                  AppButton(
                    asId == null
                        ? 'Message'
                        : 'Message as ${catalog.org(asId!).name}',
                    size: ButtonSize.s,
                    onTap: () {
                      final kind = switch (role.kind) {
                        OpportunityKind.casting => (
                          ThreadKind.casting,
                          'Casting',
                        ),
                        OpportunityKind.collab => (
                          ThreadKind.collab,
                          'Collaboration',
                        ),
                        OpportunityKind.crew => (ThreadKind.crew, 'Crew job'),
                      };
                      final id = ref
                          .read(conversationsProvider.notifier)
                          .start(
                            p.id,
                            ThreadContext(
                              kind.$1,
                              kind.$2,
                              '${role.role} · ${role.project}',
                              refId: role.id,
                            ),
                            media: role.media,
                            asId: asId,
                          );
                      mark(i.id, 'messaged');
                      Navigator.pop(context);
                      outer.push(Paths.conversation(id));
                    },
                  ),
                const SizedBox(width: 8),
                if (status == null)
                  AppButton(
                    'Not now',
                    size: ButtonSize.s,
                    variant: ButtonVariant.plain,
                    onTap: () => mark(i.id, 'notNow'),
                  ),
                if (status == 'notNow')
                  AppButton(
                    'Move back',
                    size: ButtonSize.s,
                    variant: ButtonVariant.plain,
                    onTap: () => mark(i.id, null),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static TextStyle get _meta =>
      TextStyle(fontSize: 15, height: 1.35, color: AppColors.text2);
}

/// Pick a person or house to message (`New message`).
Future<void> showNewMessageSheet(BuildContext context) => showAppSheet<void>(
  context,
  title: 'New message',
  tall: true,
  scrolls: false,
  padding: EdgeInsets.zero,
  builder: (_) => _NewMessage(outer: context),
);

class _NewMessage extends ConsumerStatefulWidget {
  const _NewMessage({required this.outer});

  final BuildContext outer;

  @override
  ConsumerState<_NewMessage> createState() => _NewMessageState();
}

class _NewMessageState extends ConsumerState<_NewMessage> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final blocked = ref.watch(blockedProvider);
    final q = _q.trim().toLowerCase();
    final people =
        catalog.people
            .where(
              (p) =>
                  p.id != Sample.viewerId &&
                  !blocked.contains(p.id) &&
                  (q.isEmpty ||
                      p.name.toLowerCase().contains(q) ||
                      p.role.toLowerCase().contains(q)),
            )
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    final orgs =
        Sample.orgs
            .where(
              (o) =>
                  !blocked.contains(o.id) &&
                  (q.isEmpty || o.name.toLowerCase().contains(q)),
            )
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    final rows = [
      for (final p in people) (p.id, p.name, p.role),
      for (final o in orgs) (o.id, o.name, 'Production house'),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.gutter,
            0,
            AppSpace.gutter,
            12,
          ),
          child: SearchField(
            hint: 'Search people and houses',
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: Text(
                    'No one matches that search.',
                    style: AppText.meta,
                  ),
                )
              : ListView(
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    0,
                    AppSpace.gutter,
                    16 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    Group(
                      children: [
                        for (final (id, name, sub) in rows)
                          GroupRow(
                            leading: PartyAvatar(id, size: 36),
                            label: name,
                            detail: sub,
                            onTap: () => _start(id),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  void _start(String withId) {
    final id = ref
        .read(conversationsProvider.notifier)
        .start(
          withId,
          const ThreadContext(
            ThreadKind.direct,
            'Direct',
            'Direct message',
            refId: 'direct',
          ),
        );
    Navigator.pop(context);
    widget.outer.push(Paths.conversation(id));
  }
}

/// Rounded search input on the fill colour (`.search`).
class SearchField extends StatelessWidget {
  const SearchField({
    required this.hint,
    required this.onChanged,
    this.autofocus = false,
    this.controller,
    super.key,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  final TextEditingController? controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 17),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: AppColors.text3),
          prefixIcon: Icon(
            LucideIcons.search,
            size: 18,
            color: AppColors.text2,
          ),
          filled: true,
          fillColor: AppColors.fill,
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadii.m),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}
