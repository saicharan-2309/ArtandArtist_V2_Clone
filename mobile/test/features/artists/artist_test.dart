import 'package:artonym/features/artists/domain/artist.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Artist.fromJson parses API payload and tolerates missing fields', () {
    final artist = Artist.fromJson({
      'id': 'a1',
      'profile_id': 'user_1',
      'display_name': 'Meera Iyer',
      'created_at': '2026-10-01T10:00:00Z',
    });

    expect(artist.displayName, 'Meera Iyer');
    expect(artist.disciplines, isEmpty);
    expect(artist.hourlyRateInr, isNull);
    expect(Artist.fromJson(artist.toJson()).id, 'a1');
  });
}
