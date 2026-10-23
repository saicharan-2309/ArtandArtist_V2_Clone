import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/stars.dart';
import '../../data/activity.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/sample_data.dart';
import '../discover/discover_data.dart';
import '../discover/widgets/discover_tiles.dart';
import '../profile/profile_data.dart';
import '../profile/widgets/profile_widgets.dart';
import 'project_screen.dart';

/// Every review of one film with the rating breakdown (`filmReviews`).
class FilmReviewsScreen extends ConsumerStatefulWidget {
  const FilmReviewsScreen(this.projectId, {super.key});

  final String projectId;

  @override
  ConsumerState<FilmReviewsScreen> createState() => _FilmReviewsState();
}

class _FilmReviewsState extends ConsumerState<FilmReviewsScreen> {
  bool _highest = false;

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final p = c.project(widget.projectId);
    final mine = ref.watch(myReviewsProvider)[p.id];
    final all = [
      ?mine,
      ...c
          .reviews(p.id)
          .where((r) => !(mine != null && r.personId == Sample.viewerId)),
    ];
    final own =
        mine ?? all.where((r) => r.personId == Sample.viewerId).firstOrNull;
    // The prototype lists written reviews only; the viewer's sits on top.
    final list = [...all.where((r) => r != own && r.text.isNotEmpty)]
      ..sort(
        (a, b) => _highest
            ? b.stars.compareTo(a.stars)
            : a.hoursAgo.compareTo(b.hoursAgo) * -1,
      );
    final n = all.length;
    final avg = n == 0
        ? 0.0
        : all.map((r) => r.stars).reduce((a, b) => a + b) / n;
    final dist = [
      for (var s = 5; s >= 1; s--)
        all.where((r) => r.stars.round() == s).length,
    ];
    final maxDist = dist.fold<int>(1, (a, b) => b > a ? b : a);

    return PageScaffold(
      title: p.title,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          8,
          AppSpace.gutter,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.l),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Column(
                    children: [
                      Text(
                        Fmt.rating(avg),
                        style: const TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                      StarRating(avg, size: 12),
                      const SizedBox(height: 4),
                      Text(
                        '$n rating${n == 1 ? '' : 's'}',
                        style: TextStyle(fontSize: 14, color: AppColors.text2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    children: [
                      for (var i = 0; i < 5; i++)
                        SizedBox(
                          height: 18,
                          child: Row(
                            children: [
                              SizedBox(
                                width: 14,
                                child: Text('${5 - i}', style: AppText.small),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: LinearProgressIndicator(
                                    value: dist[i] / maxDist,
                                    minHeight: 6,
                                    backgroundColor: AppColors.fill,
                                    color: AppColors.star,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (own != null)
            ReviewCard(
              review: own,
              age: DiscoverData.reviewAge(own, p.releaseDate),
              projectId: p.id,
            )
          else if (p.isReleased)
            AppButton(
              'Rate and review',
              size: ButtonSize.l,
              expand: true,
              variant: ButtonVariant.outline,
              onTap: () => showRateSheet(context, p.id),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              PillChip(
                label: 'Newest',
                bold: true,
                on: !_highest,
                onTap: () => setState(() => _highest = false),
              ),
              const SizedBox(width: 8),
              PillChip(
                label: 'Highest rated',
                bold: true,
                on: _highest,
                onTap: () => setState(() => _highest = true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final r in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ReviewCard(
                review: r,
                age: DiscoverData.reviewAge(r, p.releaseDate),
              ),
            ),
          if (list.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: 24),
              child: Center(
                child: Text('No reviews yet.', style: AppText.meta),
              ),
            ),
        ],
      ),
    );
  }
}

/// Everything one person has reviewed (`personReviews`).
class PersonReviewsScreen extends ConsumerWidget {
  const PersonReviewsScreen(this.personId, {super.key});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profilePersonProvider(personId));
    final mine = personId == Sample.viewerId
        ? ref.watch(myReviewsProvider)
        : const <String, FilmReview>{};
    final reviews = [
      for (final e in mine.entries) (e.key, e.value),
      ...reviewsBy(
        ref.watch(catalogProvider),
        personId,
      ).where((r) => !mine.containsKey(r.$1)),
    ];
    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          LargeTitle(
            personId == Sample.viewerId
                ? 'Your reviews'
                : "${p.name.split(' ').first}'s reviews",
          ),
          for (final (id, r) in reviews)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
                AppSpace.gutter,
                10,
              ),
              child: ProfileReviewCard(
                projectId: id,
                review: r,
                width: double.infinity,
              ),
            ),
        ],
      ),
    );
  }
}
