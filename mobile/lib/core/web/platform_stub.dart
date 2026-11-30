/// Phone versions of the browser-only helpers in `platform_web.dart`:
/// none of them apply on a phone.
library;

import 'dart:typed_data';

Object? clerkWebStorage() => null;

Object? clerkWebHttp() => null;

Uri webSsoRedirect() => throw UnsupportedError('web only');

Uri? takeWebSsoReturn() => null;

void webSsoLeaving(String? signInId) {}

Future<bool> webSsoFinish(Uri back) async => false;

void webGo(String url) => throw UnsupportedError('web only');

void onWebSignInElsewhere(void Function() changed) {}

void webReload() {}

bool? webOnline() => null;

String webKeepBytes(Uint8List bytes, String name) =>
    throw UnsupportedError('web only');

String? webSavedLink() => null;

void webSaveLink(String? link) {}
