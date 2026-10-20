import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:artonym/features/artists/data/artist_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _FakeAdapter implements HttpClientAdapter {
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      jsonEncode({
        'items': [
          {'id': 'a1', 'profile_id': 'user_1', 'display_name': 'Meera Iyer'},
        ],
        'limit': 20,
        'offset': 0,
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tempDir;
  late Box<String> box;
  late _FakeAdapter adapter;
  late ArtistRepository repository;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_test');
    Hive.init(tempDir.path);
    box = await Hive.openBox<String>('api_cache_test');
    adapter = _FakeAdapter();
    repository = ArtistRepository(Dio()..httpClientAdapter = adapter, box);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  test('serves cached results when the network fails', () async {
    final online = await repository.search('meera');
    expect(online.single.displayName, 'Meera Iyer');

    adapter.offline = true;
    final offline = await repository.search('meera');
    expect(offline.single.id, 'a1');
  });

  test('rethrows when offline with no cached data', () async {
    adapter.offline = true;
    expect(repository.search('nobody'), throwsA(isA<DioException>()));
  });
}
