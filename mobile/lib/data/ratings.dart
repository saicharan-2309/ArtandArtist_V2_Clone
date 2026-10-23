import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'personal.dart';
import 'sync.dart';
import 'world.dart';

/// Star ratings the viewer has given films, by project id. Signed in, they
/// start from the viewer's reviews in the database.
class MyRatings extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() {
    final me = ref.watch(personalProvider)?.personId;
    if (me == null) return const {};
    return {
      for (final MapEntry(key: project, value: reviews)
          in ref.read(worldProvider).reviews.entries)
        for (final r in reviews)
          if (r.personId == me) project: r.stars,
    };
  }

  /// "Rate it" on a card: stars only, any written review kept.
  void rate(String projectId, int stars, {bool save = true}) {
    state = {...state, projectId: stars.toDouble()};
    if (save) ref.read(dbSyncProvider).saveReview(projectId, stars.toDouble());
  }

  void clear(String projectId) => state = {...state}..remove(projectId);
}

final myRatingsProvider = NotifierProvider<MyRatings, Map<String, double>>(
  MyRatings.new,
);
