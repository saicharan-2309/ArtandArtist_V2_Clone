import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/widgets/app_photo.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/sample_data.dart';

/// Everything the Home screen shows, composed from the catalog for the
/// current viewer. Mirrors the prototype's "district" home layout.
class HomeFeed {
  const HomeFeed({
    required this.city,
    required this.week,
    required this.opportunities,
    required this.network,
    required this.comingSoon,
    required this.events,
    required this.films,
    required this.peopleNear,
  });

  final String city;
  final List<WeekCard> week;
  final List<Opportunity> opportunities;
  final List<NetworkCard> network;
  final List<ComingSoon> comingSoon;
  final List<AppEvent> events;
  final List<FilmTalk> films;
  final List<Person> peopleNear;
}

class WeekCard {
  const WeekCard({
    required this.id,
    required this.chip,
    required this.reason,
    required this.title,
    required this.meta,
    required this.media,
  });

  final String id;
  final String chip;
  final String reason;
  final String title;
  final String meta;
  final Media media;
}

enum LeadShape { square, round }

class NetworkRow {
  const NetworkRow({
    required this.text,
    required this.meta,
    required this.lead,
    this.shape = LeadShape.square,
    this.path,
  });

  final String text;
  final String meta;
  final Media? lead;
  final LeadShape shape;

  /// Where tapping the row goes.
  final String? path;
}

class NetworkCard {
  const NetworkCard({
    required this.title,
    required this.subtitle,
    required this.rows,
  });

  final String title;
  final String subtitle;
  final List<NetworkRow> rows;
}

class ComingSoon {
  const ComingSoon({required this.project, required this.when, this.followers});

  final Project project;
  final String when;
  final String? followers;
}

class FilmTalk {
  const FilmTalk({
    required this.project,
    required this.rating,
    required this.count,
    required this.quote,
    required this.myStars,
  });

  final Project project;
  final double rating;
  final int count;
  final FilmReview quote;
  final double? myStars;
}

final homeFeedProvider = Provider<HomeFeed>((ref) {
  final c = ref.watch(catalogProvider);
  final viewer = c.viewer;

  WeekCard eventCard(AppEvent e) => WeekCard(
    id: e.id,
    chip: '${e.type.label} · ${Fmt.dayDate(e.start)}',
    reason: e.speakerIds.contains(viewer.id)
        ? "You're speaking"
        : '${e.interestedCount} interested',
    title: e.title,
    meta: '${e.venue.split(',').first}, ${e.city} · ${c.ownerName(e.hostId)}',
    media: e.media,
  );

  WeekCard projectCard(String id, String chip, String reason, String meta) {
    final p = c.project(id);
    return WeekCard(
      id: p.id,
      chip: chip,
      reason: reason,
      title: p.title,
      meta: meta,
      media: p.media,
    );
  }

  FilmTalk film(String id, String quoteBy) {
    final reviews = c.reviews(id);
    return FilmTalk(
      project: c.project(id),
      rating: c.rating(id),
      count: reviews.length,
      quote: reviews.firstWhere((r) => r.personId == quoteBy),
      myStars: c.viewerReview(id)?.stars,
    );
  }

  String followersLine(Project p) {
    final n = [
      ...p.credits,
      ...p.added,
    ].where((cr) => c.follows(cr.personId)).length;
    return switch (n) {
      0 => '',
      1 => '1 person you follow worked on it',
      _ => '$n people you follow worked on it',
    };
  }

  final dhoop = film('dhoop', 'vikram');
  final kaaval = c.project('kaaval');

  return HomeFeed(
    city: viewer.city,
    week: [
      eventCard(c.event('ev-kaaval-premiere')),
      projectCard(
        'neela',
        'Now shooting',
        'Konark Pictures · since yesterday',
        'Hyderabad · 2 open roles',
      ),
      projectCard(
        'dhoop',
        'Out this week',
        '★ ${Fmt.rating(dhoop.rating)} · ${dhoop.count} ratings',
        '“${dhoop.quote.text}”',
      ),
      projectCard(
        'backwaters',
        'In pre-production',
        'Tidewater Films · for 2 days',
        'Kochi · 1 open role',
      ),
    ],
    opportunities: [
      c.opportunity('o-chai-ad'),
      c.opportunity('o-neela-dop'),
      c.opportunity('o-faultlines-2u'),
    ],
    network: [
      NetworkCard(
        title: 'New work',
        subtitle: 'Fresh from people you know',
        rows: [
          for (final id in ['p1', 'p-sameer-portrait', 'p-ishaan-square'])
            (() {
              final post = c.posts.firstWhere((p) => p.id == id);
              return NetworkRow(
                text: post.text,
                meta: c.person(post.authorId).name,
                lead: post.media.first,
                path: Paths.post(post.id),
              );
            })(),
        ],
      ),
      NetworkCard(
        title: 'New credits and work',
        subtitle: 'Added by people you know',
        rows: [
          NetworkRow(
            text: 'Meera Krishnan was credited on Monsoon Letters',
            meta: '2h',
            lead: c.person('meera').photo,
            shape: LeadShape.round,
            path: Paths.project('monsoon'),
          ),
          NetworkRow(
            text:
                'Sana Mirza and 3 others were credited on Fault Lines · Season 1',
            meta: '5h',
            lead: c.person('sana').photo,
            shape: LeadShape.round,
            path: Paths.project('faultlines'),
          ),
          NetworkRow(
            text: 'Nandini Rao added the project Kaaval',
            meta: '9h',
            lead: Sample.media['kaaval-1']!,
            path: Paths.project('kaaval'),
          ),
          NetworkRow(
            text: 'Vikram Sen added a new showreel',
            meta: '2d',
            lead: Sample.media['vikramreel']!,
            path: Paths.person('vikram'),
          ),
        ],
      ),
      NetworkCard(
        title: 'Hiring and availability',
        subtitle: 'Who needs crew, who is free',
        rows: [
          NetworkRow(
            text: 'Arjun Rao is looking for a gaffer in Mumbai',
            meta: '4h · Looking for crew',
            lead: c.person('arjun').photo,
            shape: LeadShape.round,
            path: Paths.person('arjun'),
          ),
          NetworkRow(
            text: 'Rhea Kapoor is open to work from 5 Oct',
            meta: '1d · Open to work',
            lead: c.person('rhea').photo,
            shape: LeadShape.round,
            path: Paths.person('rhea'),
          ),
        ],
      ),
    ],
    comingSoon: [
      ComingSoon(
        project: c.project('neela'),
        when: 'Coming 2027',
        followers: followersLine(c.project('neela')),
      ),
      ComingSoon(project: c.project('backwaters'), when: 'Coming 2027'),
      ComingSoon(
        project: kaaval,
        when: 'Releasing ${Fmt.date(kaaval.releaseDate!)}',
        followers: followersLine(kaaval),
      ),
    ],
    events: [
      c.event('ev-konark-crew'),
      c.event('ev-sound-walk'),
      c.event('ev-backwaters-wip'),
    ],
    films: [film('ratri', 'meera'), dhoop],
    peopleNear: [
      for (final id in [
        'sameer',
        'sana',
        'anvi',
        'raghu',
        'nikhil',
        'omar',
        'teja',
        'rhea',
      ])
        c.person(id),
    ],
  );
});
