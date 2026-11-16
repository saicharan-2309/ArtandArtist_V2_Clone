import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'config/env.dart';
import 'web/platform.dart';

/// Can the phone reach the server right now? Checked before something is
/// published: saving happens after the screen closes, so offline the
/// person's writing would be lost. Sample mode (no server) is always on.
Future<bool> online() async {
  // A browser can't look up addresses itself; it says whether it's online.
  if (kIsWeb) return webOnline() ?? true;
  final host = Uri.tryParse(Env.supabaseUrl)?.host ?? '';
  if (host.isEmpty) return true;
  try {
    final found = await InternetAddress.lookup(
      host,
    ).timeout(const Duration(seconds: 3));
    if (found.isEmpty) return false;
    final socket = await Socket.connect(
      found.first,
      443,
      timeout: const Duration(seconds: 3),
    );
    socket.destroy();
    return true;
  } catch (_) {
    return false;
  }
}

/// What a composer says when it stays open because the phone is offline.
const offlineKept =
    "You're offline. Nothing was lost: try again when you're connected.";
