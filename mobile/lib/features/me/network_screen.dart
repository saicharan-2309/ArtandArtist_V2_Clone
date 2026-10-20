import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';

class _Item {
  const _Item(this.actor, this.rest, this.time, this.path, {this.tag});

  final String actor;
  final String rest;
  final String time;
  final String path;
  final String? tag;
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
        ),
        _Item('vikram', ' added a new showreel', '2d', Paths.person('vikram')),
        _Item('sameer', ' added 4 new stills', '3d', Paths.person('sameer')),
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
        _Item(
          'sameer',
          ' is open to work from 12 Oct',
          '1d',
          Paths.person('sameer'),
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
    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const LargeTitle('Your network'),
          for (final (title, sub, items) in _sections)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
                AppSpace.gutter,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.sectionTitle),
                  Text(sub, style: AppText.meta),
                  const SizedBox(height: 6),
                  for (final (i, it) in items.indexed) ...[
                    if (i > 0) const Divider(height: 1, color: AppColors.line),
                    Pressable(
                      scale: 0.99,
                      onTap: () => context.push(it.path),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            PartyAvatar(it.actor, size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: _names[it.actor],
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        TextSpan(text: it.rest),
                                      ],
                                    ),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [it.time, ?it.tag].join(' · '),
                                    style: AppText.meta,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
