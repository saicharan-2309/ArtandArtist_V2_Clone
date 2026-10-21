import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/activity.dart';
import '../../data/events.dart';
import '../../data/catalog.dart';
import '../../data/sample_data.dart';
import '../discover/widgets/discover_tiles.dart';
import '../profile/widgets/profile_widgets.dart';

/// What the viewer has done: interest sent, events requested, reviews
/// written (`activity`).
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final sent = ref.watch(interestsSentProvider);
    final requests = [
      for (final r in ref.watch(eventRequestsProvider))
        if (r.personId == Sample.viewerId &&
            r.status != EventRequestStatus.withdrawn)
          r.eventId,
    ];
    final myReviews = ref.watch(myReviewsProvider);
    final reviews = [
      for (final e in myReviews.entries) (e.key, e.value),
      ...reviewsBy(Sample.viewerId).where((r) => !myReviews.containsKey(r.$1)),
    ];

    Widget head(String t, String sub) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t, style: AppText.sectionTitle),
          Text(sub, style: AppText.meta),
        ],
      ),
    );

    Widget empty(String t, String cta, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      child: Row(
        children: [
          Expanded(
            child: Text(
              t,
              style: TextStyle(fontSize: 15, color: AppColors.text2),
            ),
          ),
          AppButton(
            cta,
            size: ButtonSize.s,
            variant: ButtonVariant.outline,
            onTap: onTap,
          ),
        ],
      ),
    );

    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          0,
          AppSpace.gutter,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 0),
            child: Text(
              'Your activity',
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.34,
              ),
            ),
          ),
          const SizedBox(height: 16),
          head('Interest you showed', 'Only the production sees these'),
          if (sent.isEmpty)
            empty(
              'No interest sent yet.',
              'Find roles',
              () => context.go('/discover'),
            )
          else ...[
            for (final id in sent.keys)
              OpportunityListRow(opportunity: c.opportunity(id)),
            const SizedBox(height: 20),
          ],
          head('Events you asked to attend', 'Organisers confirm places'),
          if (requests.isEmpty)
            empty(
              'No requests yet.',
              'Browse events',
              () => context.go('/discover'),
            )
          else ...[
            for (final id in requests)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: EventTicket(event: c.event(id)),
              ),
            const SizedBox(height: 24),
          ],
          head('Film reviews', 'Public on each film'),
          const SizedBox(height: 8),
          for (final (id, r) in reviews)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ProfileReviewCard(
                projectId: id,
                review: r,
                width: double.infinity,
              ),
            ),
          if (reviews.length > 1)
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                'See all your reviews',
                variant: ButtonVariant.plain,
                onTap: () => context.push('/person/${Sample.viewerId}/reviews'),
              ),
            ),
          const SizedBox(height: 8),
          Text('Saved items live in Saved.', style: AppText.meta),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              'Open Saved',
              variant: ButtonVariant.plain,
              onTap: () => context.push(Paths.saved),
            ),
          ),
        ],
      ),
    );
  }
}
