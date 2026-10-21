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

/// Events the viewer has asked to attend.
class EventRequests extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void request(String id) => state = {...state, id};
  void withdraw(String id) => state = {...state}..remove(id);
}

final eventRequestsProvider = NotifierProvider<EventRequests, Set<String>>(
  EventRequests.new,
);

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
