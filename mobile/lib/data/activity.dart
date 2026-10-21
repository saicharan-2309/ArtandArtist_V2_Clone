import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'ratings.dart';

/// Interest the viewer has shown in roles, by opportunity id → note.
class InterestsSent extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};

  void send(String opportunityId, String note) =>
      state = {...state, opportunityId: note};

  void withdraw(String opportunityId) =>
      state = {...state}..remove(opportunityId);
}

final interestsSentProvider =
    NotifierProvider<InterestsSent, Map<String, String>>(InterestsSent.new);

/// Reviews the viewer wrote this session, by project id. Stars also go to
/// [myRatingsProvider] so cards elsewhere update.
class MyReviews extends Notifier<Map<String, FilmReview>> {
  @override
  Map<String, FilmReview> build() => const {};

  void save(String projectId, FilmReview r) {
    state = {...state, projectId: r};
    ref.read(myRatingsProvider.notifier).rate(projectId, r.stars.round());
  }

  void delete(String projectId) {
    state = {...state}..remove(projectId);
    ref.read(myRatingsProvider.notifier).clear(projectId);
  }
}

final myReviewsProvider = NotifierProvider<MyReviews, Map<String, FilmReview>>(
  MyReviews.new,
);
