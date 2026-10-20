import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ids of saved people, projects, events, roles and posts, oldest first
/// (insertion order is kept).
class Saved extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) =>
      state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};

  /// Puts back an item removed by mistake ("Undo").
  void restore(String id) {
    if (!state.contains(id)) state = {...state, id};
  }
}

final savedProvider = NotifierProvider<Saved, Set<String>>(Saved.new);
