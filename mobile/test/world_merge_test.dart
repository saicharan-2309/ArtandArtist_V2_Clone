import 'package:artonym/data/models.dart';
import 'package:artonym/data/world.dart';
import 'package:flutter_test/flutter_test.dart';

Person _p(String id, String name) =>
    Person(id: id, name: name, role: '', craft: '', city: '', years: 0);

World _w(List<Person> people, {Map<WorldKind, int> pages = const {}}) => World(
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
}
