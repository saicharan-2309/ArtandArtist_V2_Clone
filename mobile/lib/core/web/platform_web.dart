import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:clerk_auth/clerk_auth.dart' as clerk;
// ClerkFileCache isn't exported by clerk_flutter, but its config takes one.
// ignore: implementation_imports
import 'package:clerk_flutter/src/utils/clerk_file_cache.dart';
import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

/// Browser versions of the few things a phone does differently. Picked by
/// `platform.dart` only when the app is built for the web.

/// Where Clerk keeps the sign-in: the site's local storage.
Object? clerkWebStorage() => WebClerkStorage();

/// Where Google and Apple return to: this site's `/sso-callback`.
Uri webSsoRedirect() => Uri.parse('${web.window.location.origin}/sso-callback');

/// The address Google or Apple sent the browser back to, once: the
/// address bar is then tidied so a reload doesn't repeat the sign-in.
Uri? takeWebSsoReturn() {
  final here = Uri.parse(web.window.location.href);
  if (!here.path.endsWith('/sso-callback')) return null;
  web.window.history.replaceState(null, '', '/');
  return here;
}

/// A link opened before signing in, kept for the tab while Google or Apple
/// sign-in takes the browser away (the page loads again on return).
const _linkKey = 'aa_link';

String? webSavedLink() {
  try {
    return web.window.sessionStorage.getItem(_linkKey);
  } catch (_) {
    return null;
  }
}

void webSaveLink(String? link) {
  try {
    if (link == null) {
      web.window.sessionStorage.removeItem(_linkKey);
    } else {
      web.window.sessionStorage.setItem(_linkKey, link);
    }
  } catch (_) {
    // Storage blocked: after Google or Apple the person lands on Home.
  }
}

/// Where the sign-in that went to Google or Apple is remembered while the
/// browser is away (see [webSsoFinish]).
const _ssoPendingKey = 'aa_sso_sign_in';

/// Remembers which sign-in is going to Google or Apple ([signInId]), or
/// that none is (adding Google to an account signed in already).
void webSsoLeaving(String? signInId) {
  try {
    if (signInId == null) {
      web.window.localStorage.removeItem(_ssoPendingKey);
    } else {
      web.window.localStorage.setItem(_ssoPendingKey, signInId);
    }
  } catch (_) {
    // Storage blocked: the return then can't be finished; sign-in by
    // email code still works.
  }
}

/// Back from Google or Apple: finishes the sign-in before Clerk starts.
///
/// Clerk signs a phone app in by giving it a new sign-in key once Google
/// is done, in exchange for a one-time code ([back]'s
/// `rotating_token_nonce`); the old key then stops working. On a phone the
/// app is still running and Clerk's package makes the exchange. In a
/// browser the whole page loads again first, Clerk's package starts with
/// the old key, finds no sign-in under way and drops the code, and the
/// person is left on the sign-in page. So here the exchange happens first,
/// and Clerk starts with the new key. True when it's done.
Future<bool> webSsoFinish(Uri back) async {
  final nonce = back.queryParameters['rotating_token_nonce'];
  String? id;
  try {
    id = web.window.localStorage.getItem(_ssoPendingKey);
    web.window.localStorage.removeItem(_ssoPendingKey);
  } catch (_) {}
  if (nonce == null ||
      id == null ||
      !RegExp(r'^sia_[A-Za-z0-9]+$').hasMatch(id)) {
    return false;
  }
  try {
    final store = WebClerkStorage();
    await store.initialize();
    final tokenKey = store._cache.keys
        .where((k) => k.startsWith('_clerkClient_Token_'))
        .firstOrNull;
    if (tokenKey == null) return false;
    final client = BrowserClient();
    try {
      final r = await client
          .get(
            Uri.parse(
              '${web.window.location.origin}/api/clerk/v1/client/sign_ins/$id',
            ).replace(
              queryParameters: {
                'rotating_token_nonce': nonce,
                '_is_native': 'true',
              },
            ),
            headers: {
              'Accept': 'application/json',
              'Authorization': '${store._cache[tokenKey]}',
            },
          )
          .timeout(const Duration(seconds: 20));
      final key = r.headers['authorization'];
      if (r.statusCode != 200 || key == null || key.isEmpty) return false;
      store.write(tokenKey, key);
      return true;
    } finally {
      client.close();
    }
  } catch (_) {
    return false;
  }
}

/// Opens [url] in this tab (Google's and Apple's sign-in pages). A new tab
/// would be blocked as a pop-up by some browsers.
void webGo(String url) => web.window.location.assign(url);

/// Signing in or out in another tab of the site: this tab reloads to match.
void onWebSignInElsewhere(void Function() changed) {
  web.window.addEventListener(
    'storage',
    ((web.StorageEvent e) {
      if (e.key == WebClerkStorage.key) changed();
    }).toJS,
  );
}

/// Reloads the page.
void webReload() => web.window.location.reload();

/// Whether the browser says it's online.
bool? webOnline() => web.window.navigator.onLine;

/// Keeps [bytes] as a file only this page can read, and returns its
/// address, ending in `#name` so its type can still be told from it.
String webKeepBytes(Uint8List bytes, String name) {
  final blob = web.Blob([bytes.toJS].toJS);
  return '${web.URL.createObjectURL(blob)}#$name';
}

/// How Clerk's requests are sent in a browser.
Object? clerkWebHttp() => WebClerkHttp();

/// Clerk's Flutter package talks to Clerk the way a phone app does: a
/// sign-in header on every request. A browser always adds the page's
/// address (Origin) too, and Clerk refuses requests that carry both. So in
/// a browser every Clerk request goes to this site's own relay
/// (`/api/clerk`, hosting/api/clerk.js), which forwards it to Clerk server
/// to server, just like a phone. Nothing else changes: the sign-in header
/// is kept in the browser's storage (see [WebClerkStorage]).
class WebClerkHttp implements clerk.HttpService {
  WebClerkHttp();

  final _client = BrowserClient();

  static Uri _relay(Uri uri) => Uri.parse(
    '${web.window.location.origin}/api/clerk${uri.path}',
  ).replace(query: uri.query.isEmpty ? null : uri.query);

  @override
  Future<void> initialize() async {}

  @override
  void terminate() => _client.close();

  @override
  Future<bool> ping(Uri uri, {required Duration timeout}) async {
    try {
      final r = await _client.head(_relay(uri)).timeout(timeout);
      return r.statusCode < 500;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<http.Response> send(
    clerk.HttpMethod method,
    Uri uri, {
    Map<String, String>? headers,
    Map<String, dynamic>? params,
    String? body,
  }) async {
    final request = http.Request(method.toString(), _relay(uri));
    if (headers != null) request.headers.addAll(headers);
    if (params != null) {
      request.bodyFields = params.map((k, v) => MapEntry(k, v.toString()));
    }
    if (body != null) request.body = body;
    return http.Response.fromStream(await _client.send(request));
  }

  @override
  Future<http.Response> sendByteStream(
    clerk.HttpMethod method,
    Uri uri,
    http.ByteStream byteStream,
    int length,
    Map<String, String> headers,
  ) async {
    final request = http.MultipartRequest(method.toString(), _relay(uri))
      ..headers.addAll(headers)
      ..files.add(http.MultipartFile('file', byteStream, length));
    return http.Response.fromStream(await _client.send(request));
  }
}

class WebClerkStorage implements clerk.Persistor, ClerkFileCache {
  static const key = 'clerk_sdk';

  final _cache = <String, dynamic>{};
  var _loaded = false;

  @override
  Future<void> initialize() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final saved = web.window.localStorage.getItem(key);
      if (saved != null) {
        _cache.addAll(json.decode(saved) as Map<String, dynamic>);
      }
    } catch (_) {
      // Unreadable or blocked storage: start signed out.
    }
  }

  @override
  void terminate() {}

  @override
  FutureOr<T?> read<T>(String key) => _cache[key] as T?;

  @override
  FutureOr<void> write<T>(String key, T value) {
    _cache[key] = value;
    _save();
  }

  @override
  FutureOr<void> delete(String key) {
    if (_cache.remove(key) != null) _save();
  }

  void _save() {
    try {
      web.window.localStorage.setItem(key, json.encode(_cache));
    } catch (_) {
      // Private windows can refuse storage; the sign-in then lasts only
      // until the tab is closed.
    }
  }

  /// Clerk's own avatar cache. The app shows its own photos, so in a
  /// browser this is never needed and simply yields nothing.
  @override
  Stream<File> stream(
    Uri uri, {
    Duration ttl = ClerkFileCache.defaultTTL,
    Map<String, String>? headers,
  }) => const Stream.empty();
}
