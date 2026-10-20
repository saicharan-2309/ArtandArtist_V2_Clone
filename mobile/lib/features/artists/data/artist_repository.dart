import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/local_cache.dart';
import '../domain/artist.dart';

/// Network-first repository: successful responses are written to Hive and
/// served from there when the device is offline or the API is unreachable.
class ArtistRepository {
  ArtistRepository(this._api, this._cache);

  final Dio _api;
  final Box<String> _cache;

  Future<List<Artist>> search(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    final key = 'artists:search:$query:$limit:$offset';
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/api/v1/artists',
        queryParameters: {'q': query, 'limit': limit, 'offset': offset},
      );
      final items = (res.data!['items'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      await _cache.put(key, jsonEncode(items));
      return items.map(Artist.fromJson).toList();
    } on DioException {
      final cached = _cache.get(key);
      if (cached == null) rethrow;
      return (jsonDecode(cached) as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(Artist.fromJson)
          .toList();
    }
  }

  Future<Artist> get(String id) async {
    final key = 'artists:$id';
    try {
      final res = await _api.get<Map<String, dynamic>>('/api/v1/artists/$id');
      await _cache.put(key, jsonEncode(res.data));
      return Artist.fromJson(res.data!);
    } on DioException {
      final cached = _cache.get(key);
      if (cached == null) rethrow;
      return Artist.fromJson(jsonDecode(cached) as Map<String, dynamic>);
    }
  }
}

final artistRepositoryProvider = Provider<ArtistRepository>(
  (ref) =>
      ArtistRepository(ref.watch(dioProvider), ref.watch(apiCacheBoxProvider)),
);
