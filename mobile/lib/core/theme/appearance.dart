import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/local_cache.dart';

/// "System", "Light" or "Dark" (Settings → Appearance), kept on the device.
class Appearance extends Notifier<String> {
  static const _key = 'appearance';

  @override
  String build() => ref.read(prefsBoxProvider).get(_key) ?? 'System';

  void set(String v) {
    ref.read(prefsBoxProvider).put(_key, v);
    state = v;
  }
}

final appearanceProvider = NotifierProvider<Appearance, String>(Appearance.new);

ThemeMode themeModeFor(String appearance) => switch (appearance) {
  'Light' => ThemeMode.light,
  'Dark' => ThemeMode.dark,
  _ => ThemeMode.system,
};
