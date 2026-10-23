import 'sync.dart';
import 'personal.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/storage/local_cache.dart';

/// Ids of saved people, projects, events, roles and posts, oldest first
/// (insertion order is kept). Kept on the device until accounts sync.
class Saved extends Notifier<Set<String>> {
  static const _key = 'saved';

  @override
  Set<String> build() {
    if (ref.watch(personalProvider) case final p?) return p.saved;
    final raw = ref.read(prefsBoxProvider).get(_key);
    return raw == null || raw.isEmpty ? const {} : raw.split('\n').toSet();
  }

  void toggle(String id) =>
      _set(state.contains(id) ? ({...state}..remove(id)) : {...state, id});

  /// Puts back an item removed by mistake ("Undo").
  void restore(String id) {
    if (!state.contains(id)) _set({...state, id});
  }

  void _set(Set<String> next) {
    for (final id in next.difference(state)) {
      ref.read(dbSyncProvider).save(id, true);
    }
    for (final id in state.difference(next)) {
      ref.read(dbSyncProvider).save(id, false);
    }
    state = next;
    unawaited(ref.read(prefsBoxProvider).put(_key, next.join('\n')));
  }
}

final savedProvider = NotifierProvider<Saved, Set<String>>(Saved.new);
