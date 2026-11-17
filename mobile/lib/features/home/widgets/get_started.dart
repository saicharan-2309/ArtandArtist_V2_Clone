import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/pressable.dart';
import '../../../data/catalog.dart';
import '../../discover/discover_data.dart';
import '../../profile/profile_data.dart';
import '../../../shell/desktop.dart' show Desktop;

/// The steps that make a new profile worth finding, with what's left to
/// do: shown on Home until they're all done.
class GetStartedCard extends ConsumerWidget {
  const GetStartedCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(catalogProvider).viewer.id;
    final me = ref.watch(profilePersonProvider(id));
    final bio = (ref.watch(bioProvider(id)) ?? '').trim();
    final work = ref.watch(portfolioProvider(id));
    final following = ref.watch(followingProvider);

    void people() {
      ref.read(discoverViewProvider.notifier).set(DiscoverView.people);
      context.go('/discover');
    }

    final steps = [
      (
        'Add a profile photo',
        'People reply to a face.',
        me.photo != null,
        () => context.push('/edit-profile'),
      ),
      (
        'Choose your main craft',
        'So the right productions find you.',
        me.craft.isNotEmpty,
        () => context.push('/edit-profile'),
      ),
      (
        'Write a short bio',
        'A line or two about your work.',
        bio.isNotEmpty,
        () => context.push('/edit-profile'),
      ),
      (
        'Show your work',
        'Stills, frames or a reel.',
        work.isNotEmpty,
        () => context.push('/edit-profile'),
      ),
      (
        'Follow people in your craft',
        'Their work and news come to Home.',
        following.isNotEmpty,
        people,
      ),
    ];
    final done = steps.where((s) => s.$3).length;
    if (done == steps.length) return const SizedBox.shrink();

    return Container(
      // On a computer, the next card sits under it.
      margin: Desktop.of(context) ? const EdgeInsets.only(bottom: 12) : null,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      // On a computer, one of the page's white cards.
      decoration: Desktop.of(context)
          ? BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.line),
            )
          : BoxDecoration(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(AppRadii.m),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Get started',
            style: AppText.sectionTitle.copyWith(color: AppColors.text),
          ),
          const SizedBox(height: 4),
          Text('$done of ${steps.length} done', style: AppText.meta),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: done / steps.length,
              minHeight: 5,
              backgroundColor: AppColors.line,
              color: AppColors.available,
            ),
          ),
          const SizedBox(height: 8),
          for (final (title, why, ok, open) in steps)
            Pressable(
              scale: 0.985,
              semanticLabel: ok ? '$title, done' : title,
              onTap: ok ? null : open,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Icon(
                      ok ? LucideIcons.circleCheck : LucideIcons.circle,
                      size: 20,
                      color: ok ? AppColors.available : AppColors.text3,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: ok ? AppColors.text3 : AppColors.text,
                              decoration: ok
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          if (!ok) Text(why, style: AppText.meta),
                        ],
                      ),
                    ),
                    if (!ok)
                      Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: AppColors.text2,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
