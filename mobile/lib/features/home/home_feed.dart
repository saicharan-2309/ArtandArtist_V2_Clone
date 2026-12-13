import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/widgets/app_photo.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/house.dart';
import '../../data/personal.dart';
import '../../data/sample_data.dart';
import '../discover/discover_data.dart';
import 'network_activity.dart';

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
    this.event = false,
  });

  final String id;

  /// An event; otherwise a project.
  final bool event;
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
  if (ref.watch(personalProvider) != null) return _liveFeed(ref);
  final c = ref.watch(catalogProvider);
  final viewer = c.viewer;

  WeekCard eventCard(AppEvent e) => WeekCard(
    id: e.id,
    event: true,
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

/// Home from the database, for someone signed in: what's on this week,
/// roles that fit them, their network, and what's coming. Sections with
/// nothing in them are left out.
HomeFeed _liveFeed(Ref ref) {
  final c = ref.watch(catalogProvider);
  final me = c.viewer;
  final following = ref.watch(followingProvider);
  final myHouses = {for (final m in ref.watch(membershipsProvider)) m.orgId};
  final hidden = {
    ...ref.watch(closedRolesProvider).keys,
    ...ref.watch(privateRolesProvider),
  };
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final weekEnd = today.add(const Duration(days: 8));
  bool mine(String? id) => id == me.id || myHouses.contains(id);

  // Events still to come, soonest first; the ones the viewer speaks at lead.
  final upcoming = [
    for (final e in c.events)
      if (!e.cancelled &&
          (e.end ?? e.start.add(const Duration(hours: 3))).isAfter(now))
        e,
  ]..sort((a, b) => a.start.compareTo(b.start));
  final thisWeek = [
    for (final e in upcoming)
      if (e.start.isBefore(weekEnd) && e.speakerIds.contains(me.id)) e,
    for (final e in upcoming)
      if (e.start.isBefore(weekEnd) && !e.speakerIds.contains(me.id)) e,
  ];

  WeekCard eventCard(AppEvent e) => WeekCard(
    id: e.id,
    event: true,
    chip: '${e.type.label} · ${Fmt.dayDate(e.start)}',
    reason: e.speakerIds.contains(me.id)
        ? "You're speaking"
        : e.interestedCount > 0
        ? '${e.interestedCount} interested'
        : 'By ${c.ownerName(e.hostId)}',
    title: e.title,
    meta: [
      if (e.online) 'Online' else e.venue.split(',').first,
      if (!e.online && e.city.isNotEmpty) e.city,
    ].join(', '),
    media: e.media,
  );

  final public = [
    for (final p in c.projects)
      if (p.shared) p,
  ];
  bool releasingSoon(Project p) {
    final r = p.releaseDate;
    return r != null &&
        !r.isBefore(today.subtract(const Duration(days: 3))) &&
        r.isBefore(weekEnd);
  }

  final hiringProjects = [
    for (final p in public)
      if (!p.isReleased && c.hiringCount(p) > 0) p,
  ];

  WeekCard projectCard(Project p, String chip, String reason) => WeekCard(
    id: p.id,
    chip: chip,
    reason: reason,
    title: p.title,
    meta: p.format,
    media: p.media,
  );

  String hiring(Project p) {
    final n = c.hiringCount(p);
    return n == 1 ? '1 open role' : '$n open roles';
  }

  // Roles that fit: their craft, then their city, then people they follow.
  final open = [
    for (final o in c.opportunities)
      if (!hidden.contains(o.id) &&
          !mine(o.orgId ?? o.authorId) &&
          (o.closesInDays == null || o.closesInDays! >= 0))
        o,
  ];
  int fit(Opportunity o) =>
      (o.forCrafts.contains(me.craft) ? 4 : 0) +
      (me.city.isNotEmpty && o.city.contains(me.city) ? 2 : 0) +
      (following.contains(o.orgId ?? o.authorId) ? 1 : 0);
  final ranked = [...open.indexed]
    ..sort((a, b) {
      final f = fit(b.$2) - fit(a.$2);
      return f != 0 ? f : a.$1 - b.$1;
    });

  final activity = ref.watch(networkActivityProvider);
  NetworkRow row(NetworkItem it) => NetworkRow(
    text: '${c.ownerName(it.actorId)}${it.rest}',
    meta: [it.time, ?it.tag].where((s) => s.isNotEmpty).join(' · '),
    lead: it.lead ?? (c.isOrg(it.actorId) ? null : c.person(it.actorId).photo),
    shape: it.lead == null ? LeadShape.round : LeadShape.square,
    path: it.path,
  );

  String followersLine(Project p) {
    final n = {
      for (final cr in [...p.credits, ...p.added])
        if (following.contains(cr.personId)) cr.personId,
    }.length;
    return switch (n) {
      0 => '',
      1 => '1 person you follow worked on it',
      _ => '$n people you follow worked on it',
    };
  }

  final coming =
      [
        for (final p in public)
          if (!p.isReleased && (p.releaseDate?.isAfter(today) ?? true)) p,
      ]..sort((a, b) {
        // Dated releases first, soonest first.
        final ra = a.releaseDate, rb = b.releaseDate;
        if (ra != null && rb != null) return ra.compareTo(rb);
        return ra == null ? (rb == null ? 0 : 1) : -1;
      });

  FilmTalk? film(Project p) {
    final reviews = c.reviews(p.id);
    final quote = [
      for (final r in reviews)
        if (r.text.isNotEmpty && !r.spoiler) r,
    ]..sort((a, b) => b.stars.compareTo(a.stars));
    if (quote.isEmpty) return null;
    return FilmTalk(
      project: p,
      rating: c.rating(p.id),
      count: reviews.length,
      quote: quote.first,
      myStars: c.viewerReview(p.id)?.stars,
    );
  }

  final films = [
    for (final p in public)
      if (p.isReleased) ?film(p),
  ]..sort((a, b) => b.rating.compareTo(a.rating));

  final weekIds = {for (final e in thisWeek.take(2)) e.id};
  final laterEvents = [
    for (final e in upcoming)
      if (!weekIds.contains(e.id) && e.city == me.city) e,
    for (final e in upcoming)
      if (!weekIds.contains(e.id) && e.city != me.city) e,
  ];

  return HomeFeed(
    city: me.city,
    week: [
      for (final e in thisWeek.take(2)) eventCard(e),
      for (final p in public.where(releasingSoon).take(1))
        projectCard(
          p,
          'Out this week',
          c.reviews(p.id).isEmpty
              ? c.projectOwnerName(p)
              : '★ ${Fmt.rating(c.rating(p.id))} · ${c.reviews(p.id).length} ratings',
        ),
      for (final p in hiringProjects.take(2))
        projectCard(p, p.stage, '${c.projectOwnerName(p)} · ${hiring(p)}'),
    ].take(4).toList(),
    opportunities: [for (final (_, o) in ranked.take(3)) o],
    network: [
      if (activity.work.isNotEmpty)
        NetworkCard(
          title: 'New work',
          subtitle: 'Fresh from people you know',
          rows: [for (final it in activity.work.take(3)) row(it)],
        ),
      if (activity.credits.isNotEmpty)
        NetworkCard(
          title: 'New credits and work',
          subtitle: 'Added by people you know',
          rows: [for (final it in activity.credits.take(4)) row(it)],
        ),
      if (activity.hiring.isNotEmpty)
        NetworkCard(
          title: 'Hiring and availability',
          subtitle: 'Who needs crew, who is free',
          rows: [for (final it in activity.hiring.take(3)) row(it)],
        ),
    ],
    comingSoon: [
      for (final p in coming.take(3))
        ComingSoon(
          project: p,
          when: p.releaseDate != null
              ? 'Releasing ${Fmt.date(p.releaseDate!)}'
              : p.year.isEmpty
              ? p.stage
              : 'Coming ${p.year}',
          followers: followersLine(p),
        ),
    ],
    events: laterEvents.take(4).toList(),
    films: films.take(2).toList(),
    // People in their city they don't follow yet, open to work first.
    peopleNear: [
      for (final open in [true, false])
        for (final p in c.people)
          if (p.id != me.id &&
              !following.contains(p.id) &&
              !p.isPrivate &&
              c.listed(p.id) &&
              me.city.isNotEmpty &&
              p.city == me.city &&
              p.openToWork == open)
            p,
    ].take(8).toList(),
  );
}
