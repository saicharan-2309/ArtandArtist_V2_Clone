import 'dart:convert';

import 'package:artonym/data/e2e/backup.dart';
import 'package:artonym/data/e2e/contacts.dart';
import 'package:artonym/data/e2e/envelope.dart';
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
}
