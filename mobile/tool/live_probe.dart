// Dev probe: listens on a person's live channel with a real Clerk token and
// prints what arrives. Usage:
//   dart run tool/live_probe.dart <person_id> <token_file> <seconds>
// A terminal tool: it prints, and uses the supabase package the app gets
// through supabase_flutter.
// ignore_for_file: avoid_print, depend_on_referenced_packages
import 'dart:convert';
import 'dart:io';

import 'package:supabase/supabase.dart';

Future<void> main(List<String> args) async {
  final env =
      jsonDecode(File('env/dev.json').readAsStringSync())
          as Map<String, dynamic>;
  final token = File(args[1]).readAsStringSync().trim();
  final db = SupabaseClient(
    env['SUPABASE_URL'] as String,
    env['SUPABASE_PUBLISHABLE_KEY'] as String,
    accessToken: () async => token,
  );
  db
      .channel(
        'person:${args[0]}',
        opts: const RealtimeChannelConfig(private: true),
      )
      .onBroadcast(
        event: 'message',
        callback: (m) => print('message: ${jsonEncode(m)}'),
      )
      .onBroadcast(
        event: 'notification',
        callback: (m) => print('notification: ${jsonEncode(m)}'),
      )
      .onBroadcast(
        event: 'changed',
        callback: (m) => print('changed: ${jsonEncode(m)}'),
      )
      .subscribe((status, error) => print('status: $status ${error ?? ''}'));
  await Future<void>.delayed(Duration(seconds: int.parse(args[2])));
  await db.dispose();
  exit(0);
}
