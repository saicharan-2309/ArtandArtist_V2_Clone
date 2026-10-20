import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/nav_bar.dart';
import 'profile_data.dart';
import 'widgets/profile_widgets.dart';

/// Every verified credit for a person, two across (`profileCredits`).
class CreditsScreen extends ConsumerWidget {
  const CreditsScreen(this.personId, {super.key});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profilePersonProvider(personId));
    final credits = ref.watch(profileCreditsProvider(personId));
    final n = credits.length;

    return PageScaffold(
      body: LayoutBuilder(
        builder: (context, c) {
          final w = (c.maxWidth - AppSpace.gutter * 2 - 12) / 2;
          return ListView(
            padding: EdgeInsets.only(
              bottom: 24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              LargeTitle(
                'Verified credits',
                subtitle: '${p.name} · $n verified credit${n == 1 ? '' : 's'}',
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.gutter,
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 20,
                  children: [
                    for (final cr in credits)
                      CreditPosterCard(
                        credit: cr,
                        width: w,
                        onTap: () => context.push(Paths.project(cr.project.id)),
                      ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.gutter,
                  24,
                  AppSpace.gutter,
                  0,
                ),
                child: Text(
                  'Each credit was issued by the production and accepted by the person.',
                  style: AppText.meta,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
