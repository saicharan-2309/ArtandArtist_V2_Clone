import 'dart:convert';

import 'package:artonym/data/e2e/backup.dart';
import 'package:artonym/data/e2e/contacts.dart';
import 'package:artonym/core/router/routes.dart';
import 'package:artonym/data/e2e/envelope.dart';
import 'package:artonym/data/e2e/keys.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('everyone it was locked for can read it; no one else can', () async {
    final kiran = await Envelope.newKeyPair();
    final aditi = await Envelope.newKeyPair();
    final vikram = await Envelope.newKeyPair();
    final outsider = await Envelope.newKeyPair();

    final envelope = await Envelope.lock('Free on 12 Oct?', kiran, {
      'kiran': await Envelope.publicKeyOf(kiran),
      'aditi': await Envelope.publicKeyOf(aditi),
      'vikram': await Envelope.publicKeyOf(vikram),
    });
    // Through JSON, as the server stores it.
    final stored = jsonDecode(jsonEncode(envelope)) as Map<String, dynamic>;

    expect(await Envelope.unlock(stored, 'kiran', kiran), 'Free on 12 Oct?');
    expect(await Envelope.unlock(stored, 'aditi', aditi), 'Free on 12 Oct?');
    expect(await Envelope.unlock(stored, 'vikram', vikram), 'Free on 12 Oct?');
    // Not a reader, or a reader's slot with the wrong key.
    expect(await Envelope.unlock(stored, 'outsider', outsider), isNull);
    expect(await Envelope.unlock(stored, 'aditi', outsider), isNull);
    // The text isn't in what the server holds.
    expect(jsonEncode(stored).contains('12 Oct'), isFalse);
  });

  test('tampering is detected', () async {
    final kiran = await Envelope.newKeyPair();
    final aditi = await Envelope.newKeyPair();
    final envelope =
        jsonDecode(
              jsonEncode(
                await Envelope.lock('Hello', kiran, {
                  'aditi': await Envelope.publicKeyOf(aditi),
                }),
              ),
            )
            as Map<String, dynamic>;

    final changed = Map<String, dynamic>.of(envelope);
    final sealed = base64Decode(changed['c'] as String)..[0] ^= 1;
    changed['c'] = base64Encode(sealed);
    expect(await Envelope.unlock(changed, 'aditi', aditi), isNull);

    // Aditi's locked key moved to someone else's slot doesn't open.
    final moved = Map<String, dynamic>.of(envelope)
      ..['k'] = {'tara': (envelope['k'] as Map)['aditi']};
    expect(await Envelope.unlock(moved, 'tara', aditi), isNull);
  });

  test('a restored key reads old messages', () async {
    final kiran = await Envelope.newKeyPair();
    final aditi = await Envelope.newKeyPair();
    final envelope =
        jsonDecode(
              jsonEncode(
                await Envelope.lock('Before the new phone', kiran, {
                  'aditi': await Envelope.publicKeyOf(aditi),
                }),
              ),
            )
            as Map<String, dynamic>;
    final restored = await Envelope.keyPairFrom(
      await Envelope.privateKeyOf(aditi),
    );
    expect(
      await Envelope.unlock(envelope, 'aditi', restored),
      'Before the new phone',
    );
  });

  test('a backup opens with the right password only', () async {
    final kiran = await Envelope.newKeyPair();
    final private = await Envelope.privateKeyOf(kiran);
    final backup =
        jsonDecode(
              jsonEncode(
                await KeyBackup.lock(private, 'monsoon letters 2026', 'kiran'),
              ),
            )
            as Map<String, dynamic>;

    expect(
      await KeyBackup.unlock(backup, 'monsoon letters 2026', 'kiran'),
      private,
    );
    expect(
      await KeyBackup.unlock(backup, 'monsoon letters 2025', 'kiran'),
      isNull,
    );
    // Someone else's backup slot doesn't open with it.
    expect(
      await KeyBackup.unlock(backup, 'monsoon letters 2026', 'aditi'),
      isNull,
    );
    expect(jsonEncode(backup).contains('monsoon'), isFalse);
  });

  test(
    'both phones show the same security code; a swapped key changes it',
    () async {
      final kiran = await Envelope.publicKeyOf(await Envelope.newKeyPair());
      final aditi = await Envelope.publicKeyOf(await Envelope.newKeyPair());
      final intruder = await Envelope.publicKeyOf(await Envelope.newKeyPair());

      final onKirans = await ContactKeys.securityCode(
        'kiran',
        kiran,
        'aditi',
        aditi,
      );
      final onAditis = await ContactKeys.securityCode(
        'aditi',
        aditi,
        'kiran',
        kiran,
      );
      expect(onKirans, onAditis);
      expect(onKirans, hasLength(12));
      expect(onKirans.every((g) => RegExp(r'^\d{5}$').hasMatch(g)), isTrue);

      final swapped = await ContactKeys.securityCode(
        'kiran',
        kiran,
        'aditi',
        intruder,
      );
      expect(swapped, isNot(onKirans));
    },
  );

  group('another phone', () {
    test('gets every key, locked to its one-off key', () async {
      final current = await Envelope.newKeyPair();
      final replaced = await Envelope.newKeyPair();
      final oneOff = await Envelope.newKeyPair();
      // What the approving phone leaves for the new one.
      final sealed =
          jsonDecode(
                jsonEncode(
                  await Envelope.lock(
                    jsonEncode({
                      'keys': [
                        base64Encode(await Envelope.privateKeyOf(current)),
                        base64Encode(await Envelope.privateKeyOf(replaced)),
                      ],
                    }),
                    current,
                    {'kiran': await Envelope.publicKeyOf(oneOff)},
                  ),
                ),
              )
              as Map<String, dynamic>;
      // Locked by the account's key, so the new phone knows where it came from.
      expect(sealed['from'], await Envelope.publicKeyOf(current));
      expect(await Envelope.unlock(sealed, 'kiran', current), isNull);
      final opened = await Envelope.unlock(sealed, 'kiran', oneOff);
      final keys = (jsonDecode(opened!) as Map)['keys'] as List;
      expect(
        await Envelope.publicKeyOf(
          await Envelope.keyPairFrom(base64Decode(keys[1] as String)),
        ),
        await Envelope.publicKeyOf(replaced),
      );
    });

    test('reads messages locked to a key it replaced', () async {
      final aditi = await Envelope.newKeyPair();
      final before = await Envelope.newKeyPair();
      final now = await Envelope.newKeyPair();
      final old =
          jsonDecode(
                jsonEncode(
                  await Envelope.lock('Sent to the old key', aditi, {
                    'kiran': await Envelope.publicKeyOf(before),
                  }),
                ),
              )
              as Map<String, dynamic>;
      final latest =
          jsonDecode(
                jsonEncode(
                  await Envelope.lock('Sent to the new key', aditi, {
                    'kiran': await Envelope.publicKeyOf(now),
                  }),
                ),
              )
              as Map<String, dynamic>;
      MessageKeys.useForTest('kiran', now, [before]);
      expect(await MessageKeys.open(old), 'Sent to the old key');
      expect(await MessageKeys.open(latest), 'Sent to the new key');
      MessageKeys.useForTest('kiran', now);
      expect(await MessageKeys.open(old), isNull);
      MessageKeys.signOut();
    });

    test('a backup can hold several keys', () async {
      final a = await Envelope.newKeyPair();
      final b = await Envelope.newKeyPair();
      final both = [
        ...await Envelope.privateKeyOf(a),
        ...await Envelope.privateKeyOf(b),
      ];
      final backup = await KeyBackup.lock(both, 'correct horse', 'kiran');
      expect(jsonEncode(backup).length, lessThan(4000));
      final opened = await KeyBackup.unlock(backup, 'correct horse', 'kiran');
      expect(opened, both);
    });

    test('the code is the same on both phones', () async {
      const link = KeyLink(
        id: 'x',
        deviceKey: 'n2cY2b0lW8m3QXo2xVf6nE0d5J8Gk7rD1Zt4yP9qH0s=',
        deviceName: 'iPhone',
      );
      final code = await link.code();
      expect(code, matches(RegExp(r'^\d{3} \d{3}$')));
      expect(await link.code(), code);
    });
  });

  test('links shared in a chat are recognised', () {
    expect(Paths.web('/post/p1'), 'https://artandartist.co.in/post/p1');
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
