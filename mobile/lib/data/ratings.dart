import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Star ratings the viewer has given films this session, by project id.
class MyRatings extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() => const {};

  void rate(String projectId, int stars) =>
      state = {...state, projectId: stars.toDouble()};

  void clear(String projectId) => state = {...state}..remove(projectId);
}

final myRatingsProvider = NotifierProvider<MyRatings, Map<String, double>>(
  MyRatings.new,
);
