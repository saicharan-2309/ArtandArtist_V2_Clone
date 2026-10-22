import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

/// Hive boxes used for offline caching. API responses are cached as JSON
/// strings, so no type adapters are needed.
abstract final class LocalCache {
  static const apiCacheBox = 'api_cache';

  /// Small on-device flags (onboarding done, last tab, …).
  static const prefsBox = 'prefs';

  static Future<void> init() async {
    await Hive.initFlutter();
    await Hive.openBox<String>(apiCacheBox);
    await Hive.openBox<String>(prefsBox);
  }

  static Box<String> get prefs => Hive.box<String>(prefsBox);
}

final apiCacheBoxProvider = Provider<Box<String>>(
  (ref) => Hive.box<String>(LocalCache.apiCacheBox),
);

final prefsBoxProvider = Provider<Box<String>>(
  (ref) => Hive.box<String>(LocalCache.prefsBox),
);
