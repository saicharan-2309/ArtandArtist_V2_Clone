import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/catalog.dart';
import '../../data/saved.dart';
import '../discover/widgets/discover_tiles.dart';
import '../profile/widgets/profile_widgets.dart';
import '../../shell/desktop.dart' show MouseDrag;

enum _Kind { all, people, opportunities, projects, events, posts }

/// Everything the viewer bookmarked, private to them (`saved`).
class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key});

  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  _Kind _k = _Kind.all;

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final ids = ref.watch(savedProvider).toList().reversed;

    final people = [
      for (final id in ids) ?c.people.where((p) => p.id == id).firstOrNull,
    ];
    final opps = [
      for (final id in ids)
        ?c.opportunities.where((o) => o.id == id).firstOrNull,
    ];
    final projects = [
      for (final id in ids) ?c.projects.where((p) => p.id == id).firstOrNull,
    ];
    final events = [
      for (final id in ids) ?c.events.where((e) => e.id == id).firstOrNull,
    ];
    final posts = [
      for (final id in ids) ?c.posts.where((p) => p.id == id).firstOrNull,
    ];

    bool show(_Kind k) => _k == _Kind.all || _k == k;
    final empty =
        people.isEmpty &&
        opps.isEmpty &&
        projects.isEmpty &&
        events.isEmpty &&
        posts.isEmpty;
    // Saved things that were removed, or belong to someone you blocked.
    final hidden =
        ids.length -
        people.length -
        opps.length -
        projects.length -
        events.length -
        posts.length;
    final (kindEmpty, kindLabel) = switch (_k) {
      _Kind.people => (people.isEmpty, 'people'),
      _Kind.opportunities => (opps.isEmpty, 'opportunities'),
      _Kind.projects => (projects.isEmpty, 'projects'),
      _Kind.events => (events.isEmpty, 'events'),
      _Kind.posts => (posts.isEmpty, 'posts'),
      _Kind.all => (false, ''),
    };

    Widget head(String t) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Text(t, style: AppText.sectionTitle),
    );

    return PageScaffold(
      title: 'Saved',
      divider: true,
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              12,
              AppSpace.gutter,
              10,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Icon(
                    LucideIcons.bookmark,
                    size: 12,
                    color: AppColors.text2,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Private to you. People, opportunities, projects and posts you save. No one is told.',
                    style: AppText.small,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 36,
            child: MouseDrag(
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.gutter,
                ),
                children: [
                  for (final (k, label) in [
                    (_Kind.all, 'All'),
                    (_Kind.people, 'People'),
                    (_Kind.opportunities, 'Opportunities'),
                    (_Kind.projects, 'Projects'),
                    if (events.isNotEmpty) (_Kind.events, 'Events'),
                    (_Kind.posts, 'Posts'),
                  ]) ...[
                    PillChip(
                      label: label,
                      on: _k == k,
                      onTap: () => setState(() => _k = k),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (empty)
                  Padding(
                    padding: EdgeInsets.only(top: 56),
                    child: Column(
                      children: [
                        Text('Nothing saved yet', style: AppText.sectionTitle),
                        SizedBox(height: 6),
                        Text(
                          'Use the bookmark on a person, opportunity, project or post to keep it here. Only you can see this list.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.4,
                            color: AppColors.text2,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (!empty && kindEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 56),
                    child: Column(
                      children: [
                        Text(
                          'No saved $kindLabel',
                          style: AppText.sectionTitle,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Use the bookmark to keep one here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.4,
                            color: AppColors.text2,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (show(_Kind.people) && people.isNotEmpty) ...[
                  head('People'),
                  for (final p in people) PersonListRow(person: p),
                ],
                if (show(_Kind.opportunities) && opps.isNotEmpty) ...[
                  head('Opportunities'),
                  for (final o in opps) OpportunityListRow(opportunity: o),
                ],
                if (show(_Kind.projects) && projects.isNotEmpty) ...[
                  head('Projects'),
                  for (final p in projects)
                    ThumbRow(
                      media: p.media,
                      title: p.title,
                      lines: ['${p.format} · ${p.stage}'],
                      onTap: () => context.push(Paths.project(p.id)),
                    ),
                ],
                if (show(_Kind.events) && events.isNotEmpty) ...[
                  head('Events'),
                  for (final e in events)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: EventTicket(event: e),
                    ),
                ],
                if (show(_Kind.posts) && posts.isNotEmpty) ...[
                  head('Posts'),
                  const SizedBox(height: 8),
                  PostGrid(posts: posts),
                ],
                if (hidden > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: Text(
                      '$hidden saved ${hidden == 1 ? 'item is' : 'items are'} no longer available to you.',
                      style: AppText.small,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
