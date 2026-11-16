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
/// sign-in header on every request, and `_is_native` in the address. A
/// browser always adds the page's address (Origin) too, and Clerk refuses
/// requests that carry both. So in a browser the sign-in rides in Clerk's
/// own cookies instead (Clerk's normal method for websites): no sign-in
/// header, no `_is_native`, and cookies included. This works because the
/// site (app.artonym.in) and Clerk (clerk.artonym.in) share a domain.
class WebClerkHttp implements clerk.HttpService {
  WebClerkHttp();

  final _client = BrowserClient()..withCredentials = true;

  static Uri _web(Uri uri) {
    final query = Map.of(uri.queryParametersAll)..remove('_is_native');
    return uri.replace(queryParameters: query.isEmpty ? null : query);
  }

  static Map<String, String> _headers(Map<String, String>? headers) => {
    for (final e in (headers ?? const <String, String>{}).entries)
      if (e.key.toLowerCase() != 'authorization') e.key: e.value,
  };

  @override
  Future<void> initialize() async {}

  @override
  void terminate() => _client.close();

  @override
  Future<bool> ping(Uri uri, {required Duration timeout}) async {
    try {
      final r = await _client.head(_web(uri)).timeout(timeout);
      return r.statusCode == 200;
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
    // Starting up, Clerk's package asks for a new "client" (Clerk's word
    // for this browser's sign-in record) because it has no saved sign-in
    // header. In a browser the record lives in Clerk's cookie, so use the
    // one there if there is one; making a new one would sign them out.
    if (method.toString() == 'POST' && uri.path.endsWith('/v1/client')) {
      final existing = await _client.get(_web(uri), headers: _headers(headers));
      if (existing.statusCode == 200 &&
          (json.decode(existing.body) as Map<String, dynamic>)['response'] !=
              null) {
        return existing;
      }
    }
    final request = http.Request(method.toString(), _web(uri))
      ..headers.addAll(_headers(headers));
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
    final request = http.MultipartRequest(method.toString(), _web(uri))
      ..headers.addAll(_headers(headers))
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
