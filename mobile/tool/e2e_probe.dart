// Dev probe: plays one person in an end-to-end encrypted chat. Publishes a
// fresh key for them, starts a direct chat with [to], sends [text] locked,
// then listens and unlocks replies. Usage:
//   dart run tool/e2e_probe.dart <person_id> <token_file> <to> <text> <seconds>
// A terminal tool: it prints, and uses the supabase package the app gets
// through supabase_flutter.
// ignore_for_file: avoid_print, depend_on_referenced_packages
import 'dart:convert';
import 'dart:io';

import 'package:artonym/data/e2e/envelope.dart';
import 'package:supabase/supabase.dart';

Future<void> main(List<String> args) async {
  final [me, tokenFile, to, text, seconds] = args;
  final env =
      jsonDecode(File('env/dev.json').readAsStringSync())
          as Map<String, dynamic>;
  final token = File(tokenFile).readAsStringSync().trim();
  final db = SupabaseClient(
    env['SUPABASE_URL'] as String,
    env['SUPABASE_PUBLISHABLE_KEY'] as String,
    accessToken: () async => token,
  );

  final pair = await Envelope.newKeyPair();
  await db.from('person_keys').upsert({
    'person_id': me,
    'public_key': await Envelope.publicKeyOf(pair),
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  });
  print('published a key for $me');

  final conversation = await db.rpc<String>(
    'start_conversation',
    params: {
      'with_person': to,
      'with_house': null,
      'as_house': null,
      'kind': 'direct',
      'label': 'Direct',
      'detail': 'Direct message',
      'ref_id': 'direct',
      'media_path': null,
    },
  );
  final keys = await db.rpc<List<dynamic>>(
    'conversation_keys',
    params: {'conversation': conversation},
  );
  print('readers: ${[for (final k in keys) (k as Map)['person_id']]}');
  await db.from('messages').insert({
    'conversation_id': conversation,
    'sender_id': me,
    'envelope': await Envelope.lock(text, pair, {
      for (final k in keys.cast<Map<String, dynamic>>())
        k['person_id'] as String: k['public_key'] as String,
    }),
  });
  print('sent to $conversation');

  db
      .channel('person:$me', opts: const RealtimeChannelConfig(private: true))
      .onBroadcast(
        event: 'message',
        callback: (m) async {
          final p = m['payload'] as Map<String, dynamic>;
          if (p['sender_id'] == me) return;
          final opened = await Envelope.unlock(
            (p['envelope'] as Map).cast<String, dynamic>(),
            me,
            pair,
          );
          print('reply from ${p['sender_id']}: $opened');
        },
      )
      .subscribe((status, error) => print('listening: $status ${error ?? ''}'));
  await Future<void>.delayed(Duration(seconds: int.parse(seconds)));
  await db.dispose();
  exit(0);
}
