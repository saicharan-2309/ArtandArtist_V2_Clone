import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../../data/personal.dart';
import '../../data/sample_data.dart';
import '../home/network_activity.dart';

class _Item {
  const _Item(
    this.actor,
    this.rest,
    this.time,
    this.path, {
    this.tag,
    this.lead,
  });

  final String actor;
  final String rest;
  final String time;
  final String path;
  final String? tag;

  /// A square thumbnail of the work; people rows show the avatar instead.
  final Media? lead;
}

/// Recent activity from people the viewer follows (`network`).
class NetworkScreen extends ConsumerWidget {
  const NetworkScreen({super.key});

  static final _sections = [
    (
      'New credits and work',
      'Added by people you know',
      [
        _Item(
          'meera',
          ' was credited on Monsoon Letters',
          '2h',
          Paths.project('monsoon'),
        ),
        _Item(
          'sana',
          ' and 3 others were credited on Fault Lines · Season 1',
          '5h',
          Paths.project('faultlines'),
        ),
        _Item(
          'nandini',
          ' added the project Kaaval',
          '9h',
          Paths.project('kaaval'),
          lead: Sample.media['kaaval-1'],
        ),
        _Item(
          'vikram',
          ' added a new showreel',
          '2d',
          Paths.person('vikram'),
          lead: Sample.media['vikramreel'],
        ),
        _Item(
          'sameer',
          ' added 4 new stills',
          '3d',
          Paths.person('sameer'),
          lead: Sample.media['salt2'],
        ),
      ],
    ),
    (
      'Hiring and availability',
      'Who needs crew, who is free',
      [
        _Item(
          'arjun',
          ' is looking for a gaffer in Mumbai',
          '4h',
          Paths.opportunity('o-gaffer-arjun'),
          tag: 'Looking for crew',
        ),
        _Item(
          'rhea',
          ' is open to work from 5 Oct',
          '1d',
          Paths.person('rhea'),
          tag: 'Open to work',
        ),
      ],
    ),
  ];

  static const _names = {
    'meera': 'Meera Krishnan',
    'sana': 'Sana Mirza',
    'nandini': 'Nandini Rao',
    'vikram': 'Vikram Sen',
    'sameer': 'Sameer Ali',
    'arjun': 'Arjun Rao',
    'rhea': 'Rhea Kapoor',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    // Signed in: what the people they follow have actually done.
    final live = ref.watch(personalProvider) == null
        ? null
        : ref.watch(networkActivityProvider);
    _Item item(NetworkItem it) => _Item(
      it.actorId,
      it.rest,
      it.time,
      it.path,
      tag: it.tag,
      lead: it.lead,
    );
    final sections = live == null
        ? _sections
        : [
            if (live.work.isNotEmpty || live.credits.isNotEmpty)
              (
                'New credits and work',
                'Added by people you know',
                [
                  for (final it in [...live.work, ...live.credits]) item(it),
                ],
              ),
            if (live.hiring.isNotEmpty)
              (
                'Hiring and availability',
                'Who needs crew, who is free',
                [for (final it in live.hiring) item(it)],
              ),
          ];
    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const LargeTitle('Your network'),
          if (sections.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.gutter,
                vertical: 24,
              ),
              child: Text(
                'Follow people and production houses to see their new work, credits and roles here.',
                style: AppText.meta,
              ),
            ),
          for (final (title, sub, items) in sections)
            Container(
              margin: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
                AppSpace.gutter,
                14,
              ),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.l),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.sectionTitle),
                  Text(sub, style: AppText.meta),
                  const SizedBox(height: 8),
                  for (final it in items)
                    Pressable(
                      scale: 0.99,
                      onTap: () => context.push(it.path),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        // `.ccard-row`: centred, 14px text, 12px meta.
                        child: Row(
                          children: [
                            if (it.lead != null)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: SizedBox.square(
                                  dimension: 48,
                                  child: AppPhoto(it.lead),
                                ),
                              )
                            else
                              PartyAvatar(it.actor, size: 48),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text:
                                              _names[it.actor] ??
                                              c.ownerName(it.actor),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        TextSpan(text: it.rest),
                                      ],
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      height: 1.3,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    it.time,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.text2,
                                    ),
                                  ),
                                  if (it.tag != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        it.tag!,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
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
