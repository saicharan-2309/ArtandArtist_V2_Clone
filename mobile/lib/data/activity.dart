import 'sync.dart';
import 'personal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'ratings.dart';

/// Interest the viewer has shown in roles, by opportunity id → note.
class InterestsSent extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() =>
      ref.watch(personalProvider)?.interestsSent ?? const {};

  void send(String opportunityId, String note) {
    state = {...state, opportunityId: note};
    ref.read(withdrawnInterestProvider.notifier).clear(opportunityId);
    ref.read(dbSyncProvider).sendInterest(opportunityId, note);
  }

  void withdraw(String opportunityId) {
    state = {...state}..remove(opportunityId);
    ref.read(withdrawnInterestProvider.notifier).add(opportunityId);
    ref.read(dbSyncProvider).withdrawInterest(opportunityId);
  }
}

final interestsSentProvider =
    NotifierProvider<InterestsSent, Map<String, String>>(InterestsSent.new);

/// Roles the viewer withdrew from ("No longer interested").
class WithdrawnInterest extends Notifier<Set<String>> {
  @override
  Set<String> build() => ref.watch(personalProvider)?.withdrawnSent ?? const {};
  void add(String id) => state = {...state, id};
  void clear(String id) => state = {...state}..remove(id);
}

final withdrawnInterestProvider =
    NotifierProvider<WithdrawnInterest, Set<String>>(WithdrawnInterest.new);

/// Reviews the viewer wrote this session, by project id. Stars also go to
/// [myRatingsProvider] so cards elsewhere update.
class MyReviews extends Notifier<Map<String, FilmReview>> {
  @override
  Map<String, FilmReview> build() => const {};

  void save(String projectId, FilmReview r) {
    state = {...state, projectId: r};
    ref
        .read(myRatingsProvider.notifier)
        .rate(projectId, r.stars.round(), save: false);
    ref
        .read(dbSyncProvider)
        .saveReview(projectId, r.stars, body: r.text, spoiler: r.spoiler);
  }

  void delete(String projectId) {
    state = {...state}..remove(projectId);
    ref.read(myRatingsProvider.notifier).clear(projectId);
    ref.read(dbSyncProvider).deleteReview(projectId);
  }
}

final myReviewsProvider = NotifierProvider<MyReviews, Map<String, FilmReview>>(
  MyReviews.new,
);
