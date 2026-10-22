import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session.dart';
import '../../core/storage/local_cache.dart';
import '../../data/sample_data.dart';

/// Whether this device has finished the entry flow. Stored so it shows
/// once; signing out clears it.
class Onboarded extends Notifier<bool> {
  static const _key = 'onboarded';

  @override
  bool build() => ref.read(prefsBoxProvider).get(_key) == '1';

  void finish() {
    ref.read(prefsBoxProvider).put(_key, '1');
    state = true;
  }

  void reset() {
    ref.read(prefsBoxProvider)
      ..delete(_key)
      ..put(introSeenKey, '1');
    state = false;
    if (Sample.viewerId != 'kiran') AppSession.switchTo('kiran');
  }

  static const introSeenKey = 'introSeen';

  /// Signed out before, so skip the intro slides next time.
  bool get introSeen => ref.read(prefsBoxProvider).get(introSeenKey) == '1';
}

final onboardedProvider = NotifierProvider<Onboarded, bool>(Onboarded.new);

/// What the person said brings them here; Home leans on it.
class _Intents extends Notifier<Set<String>> {
  @override
  Set<String> build() => {Sample.viewerId == 'aditi' ? 'hire' : 'work'};
  void set(Set<String> v) => state = v;
}

final intentsProvider = NotifierProvider<_Intents, Set<String>>(_Intents.new);
