import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ids of saved people, projects, events and opportunities.
class Saved extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) =>
      state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};
}

final savedProvider = NotifierProvider<Saved, Set<String>>(Saved.new);
