import '../../data/world.dart';
import '../../data/house.dart' show CreditState;
import '../../data/personal.dart';
import '../../data/sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/sample_data.dart';

import '../../core/widgets/app_photo.dart';

import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/profiles.dart';
import 'profile_fields.dart' show detailsFrom, skillsFrom;

/// The viewer's availability (`Open to work from 3 Oct`).
class Availability {
  const Availability({required this.open, this.from, this.where = ''});

  final bool open;

  /// Null means "from now".
  final DateTime? from;
  final String where;

  Availability copyWith({
    bool? open,
    DateTime? from,
    bool fromNow = false,
    String? where,
  }) => Availability(
    open: open ?? this.open,
    from: fromNow ? null : from ?? this.from,
    where: where ?? this.where,
  );
}

class _AvailabilityNotifier extends Notifier<Availability> {
  @override
  Availability build() {
    if (ref.watch(personalProvider)?.profile case final row?) {
      final from = row['available_from'] as String?;
      return Availability(
        open: row['open_to_work'] as bool? ?? false,
        from: from == null ? null : DateTime.parse(from),
        where: row['work_where'] as String? ?? '',
      );
    }
    final now = DateTime.now();
    return switch (Sample.viewerId) {
      'tara' => const Availability(
        open: true,
        where: 'Mumbai · self-tapes anywhere',
      ),
      'aditi' => const Availability(open: false, where: 'Hyderabad'),
      'kiran' => Availability(
        open: true,
        from: DateTime(now.year, 10, 3),
        where: 'Hyderabad · will travel',
      ),
      // Anyone else: what their profile says.
      _ => () {
        final v = ref.read(catalogProvider).viewer;
        return Availability(open: v.isAvailable, where: v.city);
      }(),
    };
  }

  void set(Availability a) {
    state = a;
    ref.read(dbSyncProvider).saveAvailability(a);
  }
}

final availabilityProvider =
    NotifierProvider<_AvailabilityNotifier, Availability>(
      _AvailabilityNotifier.new,
    );

/// Edits the viewer has made to their own profile on this device.
class ViewerProfile {
  const ViewerProfile({this.person, this.bio});

  final Person? person;
  final String? bio;
}

class _ViewerProfileNotifier extends Notifier<ViewerProfile> {
  @override
  ViewerProfile build() => const ViewerProfile();

  void save({required Person person, required String bio}) {
    state = ViewerProfile(person: person, bio: bio);
    ref.read(viewerEditProvider.notifier).set(person);
    ref.read(dbSyncProvider).saveProfile(person, bio);
  }

  void setPhoto(Media photo) {
    final c = ref.read(catalogProvider);
    final p = (state.person ?? c.viewer).copyWith(photo: photo);
    // Keep the bio they have, from the database when signed in.
    save(person: p, bio: state.bio ?? ref.read(bioProvider(p.id)) ?? '');
  }
}

final viewerProfileProvider =
    NotifierProvider<_ViewerProfileNotifier, ViewerProfile>(
      _ViewerProfileNotifier.new,
    );

/// A person as shown on their profile, with the viewer's own edits applied.
final profilePersonProvider = Provider.family<Person, String>((ref, id) {
  final base = ref.watch(catalogProvider).person(id);
  if (id != ref.watch(catalogProvider).viewer.id) return base;
  return ref.watch(viewerProfileProvider).person ?? base;
});

final bioProvider = Provider.family<String?, String>((ref, id) {
  if (id == ref.watch(catalogProvider).viewer.id) {
    return ref.watch(viewerProfileProvider).bio ??
        ref.watch(personalProvider)?.profile['bio'] as String? ??
        Profiles.bios[id];
  }
  if (ref.watch(personalProvider) != null) {
    final bio = ref.watch(personRowProvider(id)).value?['bio'] as String?;
    return bio == null || bio.isEmpty ? null : bio;
  }
  return Profiles.bios[id];
});

/// Credits waiting for the viewer. Accepting one moves it onto the profile.
class PendingCredits extends Notifier<List<PendingCredit>> {
  @override
  List<PendingCredit> build() {
    if (ref.watch(personalProvider) case final p?) {
      final c = ref.watch(catalogProvider);
      return [
        for (final a in p.associations)
          if (a.personId == p.personId &&
              (a.credit == CreditState.proposed ||
                  a.credit == CreditState.correction))
            PendingCredit(
              id: a.id,
              orgId: c.project(a.projectId).orgIds.firstOrNull ?? '',
              projectId: a.projectId,
              role: a.creditLine ?? a.workingRole,
              workingRole: a.workingRole,
            ),
      ];
    }
    return Sample.viewerId == 'kiran' ? Profiles.pendingCredits : const [];
  }

  void resolve(String id) => state = [
    for (final c in state)
      if (c.id != id) c,
  ];
}

final pendingCreditsProvider =
    NotifierProvider<PendingCredits, List<PendingCredit>>(PendingCredits.new);

/// Credits the viewer accepted in this session, shown with the others.
class _AcceptedNotifier extends Notifier<List<PendingCredit>> {
  @override
  List<PendingCredit> build() => const [];
  void add(PendingCredit c) => state = [c, ...state];
}

final acceptedCreditsProvider =
    NotifierProvider<_AcceptedNotifier, List<PendingCredit>>(
      _AcceptedNotifier.new,
    );

/// A verified credit as shown on a profile: project, role and the house
/// that issued it.
class ProfileCredit {
  const ProfileCredit(this.project, this.role, this.orgName);

  final Project project;
  final String role;
  final String? orgName;
}

final profileCreditsProvider = Provider.family<List<ProfileCredit>, String>((
  ref,
  personId,
) {
  final c = ref.watch(catalogProvider);
  final accepted = personId == c.viewer.id
      ? ref.watch(acceptedCreditsProvider)
      : const <PendingCredit>[];
  String? house(Project p) =>
      p.orgIds.isEmpty ? null : c.org(p.orgIds.first).name;
  final list = [
    for (final a in accepted)
      ProfileCredit(c.project(a.projectId), a.role, c.org(a.orgId).name),
    for (final p in c.projects)
      for (final cr in p.credits)
        if (cr.personId == personId) ProfileCredit(p, cr.role, house(p)),
  ];
  list.sort((a, b) => b.project.year.compareTo(a.project.year));
  return list;
});

/// The viewer's edits to skills, details and links.
class _ExtraNotifier extends Notifier<ProfileExtra?> {
  @override
  ProfileExtra? build() => null;
  void set(ProfileExtra e) {
    final before = state?.reel;
    state = e;
    if (e.reel != before) ref.read(dbSyncProvider).saveReel(e.reel);
  }
}

final viewerExtraProvider = NotifierProvider<_ExtraNotifier, ProfileExtra?>(
  _ExtraNotifier.new,
);

final profileExtraProvider = Provider.family<ProfileExtra, String>((ref, id) {
  // Signed in: from the database, the viewer's own edits on top.
  if (ref.watch(personalProvider) case final me?) {
    final c = ref.watch(catalogProvider);
    if (id == me.personId) {
      return ref.watch(viewerExtraProvider) ?? _extraFrom(me.profile, c);
    }
    final row = ref.watch(personRowProvider(id)).value;
    return row == null
        ? const ProfileExtra()
        : _extraFrom(row, c, allDetails: true);
  }
  if (id == ref.watch(catalogProvider).viewer.id) {
    return ref.watch(viewerExtraProvider) ?? Profiles.extra(id);
  }
  return Profiles.extra(id);
});

/// What a profile shows from a person's row: skills, details, links,
/// featured work and reel.
ProfileExtra _extraFrom(
  Map<String, dynamic> row,
  Catalog c, {
  bool allDetails = false,
}) {
  final e = profileEditFrom(row);
  final reel = row['reel'];
  return ProfileExtra(
    skills: skillsFrom(e),
    details: detailsFrom(e, all: allDetails),
    links: [for (final l in e.links) l.label],
    workLinks: [
      for (final f in e.featured)
        f.isProject
            ? (c.projects
                      .where((p) => p.id == f.projectId)
                      .firstOrNull
                      ?.title ??
                  '')
            : f.title,
    ].where((t) => t.isNotEmpty).toList(),
    reel: reel is Map
        ? Reel(
            '${reel['title'] ?? 'Showreel'}',
            WorldRepository.media(reel['cover']) ?? const Media(''),
            '${reel['duration'] ?? ''}',
            url: reel['url'] as String?,
          )
        : null,
  );
}

/// The viewer's portfolio after removals and reordering.
class _PortfolioNotifier extends Notifier<List<WorkImage>?> {
  @override
  List<WorkImage>? build() => null;
  void set(List<WorkImage> w) {
    state = w;
    ref.read(dbSyncProvider).savePortfolio(w);
  }
}

final viewerPortfolioProvider =
    NotifierProvider<_PortfolioNotifier, List<WorkImage>?>(
      _PortfolioNotifier.new,
    );

final portfolioProvider = Provider.family<List<WorkImage>, String>((ref, id) {
  // Signed in: the database's, the viewer's edits on top.
  if (ref.watch(personalProvider) case final me?) {
    if (id == me.personId) {
      return ref.watch(viewerPortfolioProvider) ??
          workImagesFrom(me.profile['work_images']);
    }
    return workImagesFrom(
      ref.watch(personRowProvider(id)).value?['work_images'],
    );
  }
  if (id == ref.watch(catalogProvider).viewer.id) {
    return ref.watch(viewerPortfolioProvider) ??
        Profiles.portfolios[id] ??
        const [];
  }
  return Profiles.portfolios[id] ?? const [];
});
