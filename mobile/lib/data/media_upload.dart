import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/auth/clerk_session.dart';
import '../core/widgets/app_photo.dart';
import 'chat_media.dart';
import 'sync.dart';

/// Puts photos picked on the phone into storage, in the person's own
/// folder (`<account>/<id>.jpg`), and gives back the path the database
/// keeps. The access rules only let an account write to its own folder.
class MediaUploader {
  /// Uploads by file, so a photo used twice goes up once.
  final _uploads = <String, Future<String>>{};

  /// The path to store for [m]: a stored photo keeps its path, a bundled
  /// sample keeps its 'sample/...' path as the seed writes them, and a
  /// photo from the phone is uploaded first.
  /// [bucket] is `media` (public photos) or `documents` (private).
  Future<String?> pathFor(Media? m, {String bucket = 'media'}) async {
    if (m == null) return null;
    if (m.stored case final stored?) return stored;
    if (m.file case final file?) {
      // Video comes with its own service later; it stays on the phone.
      if (_isVideo(file)) return null;
      final key = '$bucket:$file';
      return _uploads[key] ??= _upload(file, bucket).catchError((Object e) {
        _uploads.remove(key);
        throw e;
      });
    }
    if (m.path.isEmpty) return null;
    return Media.asset(m.path).replaceFirst('assets/images/', 'sample/');
  }

  Future<String> _upload(String file, String bucket) async {
    final owner = ClerkSession.state?.user?.id;
    if (owner == null) throw StateError('Not signed in');
    if (bucket == 'media') return _photo(file, owner);
    final dot = file.lastIndexOf('.');
    final ext = dot < 0 ? 'jpg' : file.substring(dot + 1).toLowerCase();
    final path = '$owner/${newId()}.$ext';
    final options = FileOptions(
      contentType: switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'heic' => 'image/heic',
        _ => 'image/jpeg',
      },
      // Each upload gets a new name, so it never changes.
      cacheControl: '31536000',
    );
    final storage = Supabase.instance.client.storage.from(bucket);
    if (kIsWeb) {
      // A browser's picked file is a page-local address: send its bytes.
      final bytes = await XFile(file.split('#').first).readAsBytes();
      await storage.uploadBinary(path, bytes, fileOptions: options);
    } else {
      await storage.upload(path, File(file), fileOptions: options);
    }
    return path;
  }

  /// A public photo: made smaller (and stripped of location) on the phone,
  /// with a small copy beside it (`<id>_s.jpg`, see [Media.small]) for
  /// wherever it's shown small, so it loads fast on a slow network.
  Future<String> _photo(String file, String owner) async {
    final raw = await XFile(file.split('#').first).readAsBytes();
    final ready = await preparePublicPhoto(raw);
    final id = newId();
    final storage = Supabase.instance.client.storage.from('media');
    const options = FileOptions(
      contentType: 'image/jpeg',
      // Each upload gets a new name, so it never changes.
      cacheControl: '31536000',
    );
    // The small copy first: what most screens show.
    await storage.uploadBinary(
      '$owner/${id}_s.jpg',
      ready.small,
      fileOptions: options,
    );
    final path = '$owner/$id.jpg';
    await storage.uploadBinary(path, ready.full, fileOptions: options);
    return path;
  }

  static bool _isVideo(String file) => RegExp(
    r'\.(mp4|mov|m4v|3gp|webm|mkv)$',
    caseSensitive: false,
  ).hasMatch(file);
}

final mediaUploader = MediaUploader();
