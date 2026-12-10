import 'dart:convert';

import 'package:artonym/core/router/routes.dart';
import 'package:artonym/data/e2e/envelope.dart';
import 'package:artonym/data/e2e/keys.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

/// As the server stores it.
Future<Map<String, dynamic>> _locked(
  String text,
  SimpleKeyPair from,
  Map<String, SimpleKeyPair> readers,
) async =>
    jsonDecode(
          jsonEncode(
            await Envelope.lock(text, from, {
              for (final MapEntry(:key, :value) in readers.entries)
                key: await Envelope.publicKeyOf(value),
            }),
          ),
        )
        as Map<String, dynamic>;

void main() {
  test(
    'messages locked before open for everyone they were locked for',
    () async {
      final kiran = await Envelope.newKeyPair();
      final aditi = await Envelope.newKeyPair();
      final outsider = await Envelope.newKeyPair();
      final stored = await _locked('Free on 12 Oct?', kiran, {
        'kiran': kiran,
        'aditi': aditi,
      });
      expect(await Envelope.unlock(stored, 'kiran', kiran), 'Free on 12 Oct?');
      expect(await Envelope.unlock(stored, 'aditi', aditi), 'Free on 12 Oct?');
      expect(await Envelope.unlock(stored, 'outsider', outsider), isNull);
      expect(await Envelope.unlock(stored, 'aditi', outsider), isNull);
    },
  );

  test('tampering is detected', () async {
    final kiran = await Envelope.newKeyPair();
    final aditi = await Envelope.newKeyPair();
    final envelope = await _locked('Hello', kiran, {'aditi': aditi});
    final changed = Map<String, dynamic>.of(envelope);
    final sealed = base64Decode(changed['c'] as String)..[0] ^= 1;
    changed['c'] = base64Encode(sealed);
    expect(await Envelope.unlock(changed, 'aditi', aditi), isNull);
  });

  test('any of their keys opens an old message', () async {
    final aditi = await Envelope.newKeyPair();
    final first = await Envelope.newKeyPair();
    final second = await Envelope.newKeyPair();
    final toFirst = await _locked('To the first phone', aditi, {
      'kiran': first,
    });
    final toSecond = await _locked('To the second phone', aditi, {
      'kiran': second,
    });
    MessageKeys.useForTest('kiran', [second, first]);
    expect(await MessageKeys.open(toFirst), 'To the first phone');
    expect(await MessageKeys.open(toSecond), 'To the second phone');
    MessageKeys.useForTest('kiran', [second]);
    expect(await MessageKeys.open(toFirst), isNull);
    MessageKeys.signOut();
    expect(await MessageKeys.open(toSecond), isNull);
  });

  test('links shared in a chat are recognised', () {
    expect(Paths.web('/post/p1'), 'https://www.artandartist.co.in/post/p1');
    expect(Paths.shared('Kiran: Day 3 · https://artandartist.co.in/post/p1'), (
      path: '/post/p1',
      label: 'Kiran: Day 3',
    ));
    // Sent before the domain moved.
    expect(
      Paths.shared('https://artandartist.in/project/neela')?.path,
      '/project/neela',
    );
    expect(Paths.shared('see https://artandartist.co.in/post/p1 now'), isNull);
    expect(Paths.shared('https://example.com/post/p1'), isNull);
    expect(Paths.shared('Hello'), isNull);
  });
}
