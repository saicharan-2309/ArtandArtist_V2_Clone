import 'package:artonym/data/models.dart';
import 'package:artonym/data/world.dart';
import 'package:flutter_test/flutter_test.dart';

Person _p(String id, String name) =>
    Person(id: id, name: name, role: '', craft: '', city: '', years: 0);

World _w(
  List<Person> people, {
  Map<WorldKind, int> pages = const {},
  Set<String>? listed,
}) => World(
  people: people,
  orgs: const [],
  projects: const [],
  opportunities: const [],
  events: const [],
  posts: const [],
  reviews: const {},
  following: const {},
  live: true,
  pages: pages,
  listed: listed,
);

void main() {
  test('a page adds new items, replaces ones it has again, and moves on', () {
    final first = _w(
      [_p('a', 'Asha'), _p('b', 'Bala')],
      pages: {WorldKind.people: 2},
    );
    final next = _w(
      [_p('b', 'Bala R'), _p('c', 'Chitra')],
      pages: {WorldKind.people: 4},
    );
    final merged = first.merge(next);

    expect(merged.people.map((p) => p.id), ['a', 'b', 'c']);
    expect(merged.people.firstWhere((p) => p.id == 'b').name, 'Bala R');
    expect(merged.pages[WorldKind.people], 4);
    expect(merged.has(WorldKind.people, 'c'), isTrue);
    expect(merged.has(WorldKind.people, 'z'), isFalse);
    // An older page arriving late doesn't move the offset back.
    expect(merged.merge(first).pages[WorldKind.people], 4);
  });

  test('only people a listing gave are listed, page after page', () {
    // Bo is here because of a chat, not because a listing gave him: he
    // turned off "Show me in search", so Discover mustn't list him.
    final first = _w([_p('a', 'Asha'), _p('b', 'Bo')], listed: {'a'});
    final fetched = _w([_p('c', 'Chitra')], listed: const {});
    final page = _w([_p('d', 'Dev')], listed: {'d'});
    final merged = first.merge(fetched).merge(page);

    expect(merged.listed, {'a', 'd'});
    // The sample lists everyone.
    expect(_w([_p('a', 'Asha')]).listed, isNull);
    expect(_w([]).merge(_w([])).listed, isNull);
  });
}
