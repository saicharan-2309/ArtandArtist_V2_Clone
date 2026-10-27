import '../inbox/inbox_data.dart' show blockedProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/routes.dart';
import '../../core/widgets/app_photo.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../discover/discover_data.dart';

/// One thing someone the viewer follows did: "Meera Krishnan was credited
/// on Monsoon Letters".
class NetworkItem {
  const NetworkItem({
    required this.actorId,
    required this.rest,
    required this.path,
    this.time = '',
    this.lead,
    this.tag,
  });

  /// The person or house; the row starts with their name.
  final String actorId;

  /// What follows the name.
  final String rest;
  final String path;
  final String time;

  /// A square thumbnail of the work; rows about a person show them instead.
  final Media? lead;

  /// "Looking for crew", "Open to work".
  final String? tag;
}

/// What the people and houses the viewer follows have been doing, built
/// from the world: new work, credits, roles they posted, and who is free.
class NetworkActivity {
  const NetworkActivity({
    required this.work,
    required this.credits,
    required this.hiring,
  });

  /// Posts with photos, newest first.
  final List<NetworkItem> work;

  /// Credits on shared projects.
  final List<NetworkItem> credits;

  /// Roles they posted, and who is open to work.
  final List<NetworkItem> hiring;

  bool get isEmpty => work.isEmpty && credits.isEmpty && hiring.isEmpty;
}

final networkActivityProvider = Provider<NetworkActivity>((ref) {
  final c = ref.watch(catalogProvider);
  final blocked = ref.watch(blockedProvider);
  final following = {
    for (final id in ref.watch(followingProvider))
      if (!blocked.contains(id)) id,
  };
  final hidden = {
    ...ref.watch(closedRolesProvider).keys,
    ...ref.watch(privateRolesProvider),
  };
  bool followed(String? id) => id != null && following.contains(id);

  return NetworkActivity(
    work: [
      for (final p in c.posts)
        if (followed(p.authorId) && p.media.isNotEmpty)
          NetworkItem(
            actorId: p.authorId,
            rest: p.project == null
                ? ' shared new work'
                : ' shared work from ${p.project}',
            time: p.time,
            path: Paths.post(p.id),
            lead: p.media.first,
          ),
    ],
    credits: [
      for (final p in c.projects)
        if (p.shared)
          for (final cr in p.credits)
            if (followed(cr.personId))
              NetworkItem(
                actorId: cr.personId,
                rest: ' was credited on ${p.title}',
                path: Paths.project(p.id),
              ),
    ],
    hiring: [
      for (final o in c.opportunities)
        if (!hidden.contains(o.id) &&
            (o.closesInDays == null || o.closesInDays! >= 0) &&
            followed(o.orgId ?? o.authorId))
          NetworkItem(
            actorId: (o.orgId ?? o.authorId)!,
            rest:
                ' is looking for ${_article(o.role)} ${o.role}'
                '${o.city.isEmpty ? '' : ' in ${o.city}'}',
            time: o.postedAgo,
            path: Paths.opportunity(o.id),
            tag: 'Looking for crew',
          ),
      for (final id in following)
        if (!c.isOrg(id) && c.canSee(id) && c.person(id).openToWork)
          NetworkItem(
            actorId: id,
            rest: switch (c.person(id).availableFrom) {
              final from? => ' is open to work from $from',
              null => ' is open to work',
            },
            path: Paths.person(id),
            tag: 'Open to work',
          ),
    ],
  );
});

String _article(String role) =>
    RegExp('^[aeiou]', caseSensitive: false).hasMatch(role) ? 'an' : 'a';
