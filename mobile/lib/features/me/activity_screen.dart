import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/group_list.dart';
import '../../data/activity.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/saved.dart';
import '../discover/widgets/discover_tiles.dart';

/// "Your activity": Saved, roles you sent interest to, and collaborations
/// you posted (`activity`).
Future<void> showActivitySheet(BuildContext context) => showAppSheet<void>(
  context,
  title: 'Your activity',
  tall: true,
  builder: (_) => _Activity(outer: context),
);

class _Activity extends ConsumerWidget {
  const _Activity({required this.outer});

  final BuildContext outer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final saved = ref.watch(savedProvider).length;
    final sent = [
      for (final id in ref.watch(interestsSentProvider).keys)
        ?c.opportunities.where((o) => o.id == id).firstOrNull,
    ];
    final collabs = c.opportunities
        .where((o) => o.authorId == c.viewer.id)
        .toList();

    Widget section(String title, List<Opportunity> items, String empty) =>
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: AppText.sectionTitle),
              const SizedBox(height: 6),
              if (items.isEmpty)
                Text(empty, style: AppText.meta)
              else
                for (final o in items)
                  OpportunityListRow(
                    opportunity: o,
                    onTap: () {
                      Navigator.pop(context);
                      outer.push(Paths.opportunity(o.id));
                    },
                  ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Group(
          children: [
            GroupRow(
              icon: LucideIcons.bookmark,
              label: 'Saved',
              value: saved == 0 ? null : '$saved',
              onTap: () {
                Navigator.pop(context);
                outer.push(Paths.saved);
              },
            ),
          ],
        ),
        section('Sent', sent, 'Roles you respond to appear here.'),
        section('Your collaborations', collabs, 'Nothing posted yet.'),
      ],
    );
  }
}
