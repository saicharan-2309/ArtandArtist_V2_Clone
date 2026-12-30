import 'dart:async';
import 'dart:convert';
import 'dart:io'
    show File, FileMode, HttpClient, HttpClientRequest, HttpHeaders;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_compress/video_compress.dart';
import 'package:video_player/video_player.dart';

/// Photos and videos in chats (the chat media migration).
///
/// Made to show quickly on a slow network. Before anything is sent the
/// phone makes three versions of a photo: the photo itself (at most 1600
/// pixels, which also drops its location and camera details), a small copy
/// for the chat (960 pixels, sharp in a bubble, about 100 KB) and a tiny
/// blurred preview (about a kilobyte) that travels inside the message. The other person sees the
/// preview at once, the small copy a moment later, and the full photo only
/// when they open it. Videos are made smaller on the phone (960×540) and get
/// a still from their first frame the same way.

/// What older versions of the app show for a photo or video sent without a
/// caption (they don't know about media). Hidden by this version.
const photoText = '📷 Photo';
const voiceText = '🎤 Voice message';
const videoText = '🎥 Video';

/// The same for a document: its name.
String fileText(String name) => '📄 $name';

/// Documents that can be sent, by extension, and the type each is stored
/// as (the chat documents migration allows these). Screenplays from Final
/// Draft (.fdx) and Fountain go as XML and plain text.
const documentTypes = {
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx':
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'rtf': 'application/rtf',
  'txt': 'text/plain',
  'csv': 'text/csv',
  'fdx': 'application/xml',
  'fountain': 'text/plain',
};

/// Longest video, and largest file, that can be sent.
const maxVideoSeconds = 180;
const maxFileBytes = 50 * 1024 * 1024;

/// Where a photo, video or document being sent has got to.
enum SendStage {
  /// In line behind another video (the phone makes one smaller at a time).
  waiting,

  /// Being made smaller on the phone.
  preparing,

  /// Going up.
  uploading,
}

/// Stops a photo, video or document being sent: [cancel] is pressed, and
/// whatever is running stops and throws [SendCancelled].
class SendCancel {
  bool _cancelled = false;
  bool get cancelled => _cancelled;
  final _then = <void Function()>[];

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final f in List.of(_then)) {
      f();
    }
  }

  /// Runs [f] when it's cancelled; the function returned unhooks it.
  void Function() whenCancelled(void Function() f) {
    _then.add(f);
    return () => _then.remove(f);
  }

  void check() {
    if (_cancelled) throw const SendCancelled();
  }
}

/// Sending was stopped by the person.
class SendCancelled implements Exception {
  const SendCancelled();
}

/// A photo, video or document in a message.
class ChatMedia {
  const ChatMedia({
    required this.kind,
    this.name,
    this.size,
    this.path,
    this.thumb,
    this.width,
    this.height,
    this.preview,
    this.seconds,
    this.local,
    this.sending = false,
    this.failed = false,
    this.stage,
    this.progress,
  });

  /// 'photo', 'video' or 'file' (a document).
  final String kind;
  bool get isVideo => kind == 'video';
  bool get isFile => kind == 'file';
  bool get isAudio => kind == 'audio';

  /// A document's file name and size in bytes.
  final String? name;
  final int? size;

  /// The text older versions of the app show for it without a caption.
  String get placeholder => switch (kind) {
    'video' => videoText,
    'audio' => voiceText,
    'file' => fileText(name ?? 'Document'),
    _ => photoText,
  };

  /// What it is, for messages: "photo", "video" or "document".
  String get noun => switch (kind) {
    'video' => 'video',
    'audio' => 'voice message',
    'file' => 'document',
    _ => 'photo',
  };

  /// Where the file and its small copy are, in the `chat` bucket.
  final String? path;
  final String? thumb;

  final int? width;
  final int? height;

  /// The tiny blurred preview (a JPEG), shown before anything loads.
  final Uint8List? preview;

  /// A video's length.
  final int? seconds;

  /// The sender's own copy: shown from the phone, nothing to download.
  final PreparedMedia? local;

  /// Still being made smaller or uploaded; or that failed or was stopped
  /// (tap to try again).
  final bool sending;
  final bool failed;

  /// While sending: how far it's got (0 to 1, null when not known).
  final SendStage? stage;
  final double? progress;

  /// Width over height, kept within reason for the chat.
  double get aspect {
    final w = width, h = height;
    if (w == null || h == null || w <= 0 || h <= 0) {
      return isVideo ? 16 / 9 : 4 / 3;
    }
    return (w / h).clamp(0.56, 1.8);
  }

  static ChatMedia? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'];
    if (kind != 'photo' &&
        kind != 'video' &&
        kind != 'file' &&
        kind != 'audio') {
      return null;
    }
    Uint8List? preview;
    if (json['preview'] case final String p when p.isNotEmpty) {
      try {
        preview = base64Decode(p);
      } on FormatException {
        preview = null;
      }
    }
    int? n(Object? v) => v is num ? v.round() : null;
    return ChatMedia(
      kind: kind as String,
      name: json['name'] as String?,
      size: n(json['size']),
      path: json['path'] as String?,
      thumb: json['thumb'] as String?,
      width: n(json['w']),
      height: n(json['h']),
      preview: preview,
      seconds: n(json['seconds']),
    );
  }

  ChatMedia copyWith({
    String? path,
    String? thumb,
    PreparedMedia? local,
    bool? sending,
    bool? failed,
    SendStage? stage,
    double? progress,
  }) => ChatMedia(
    kind: kind,
    name: local?.name ?? name,
    size: local?.size ?? size,
    path: path ?? this.path,
    thumb: thumb ?? this.thumb,
    width: local?.width ?? width,
    height: local?.height ?? height,
    preview: local?.preview ?? preview,
    seconds: local?.seconds ?? seconds,
    local: local ?? this.local,
    sending: sending ?? this.sending,
    failed: failed ?? this.failed,
    // Where it's got to only means something while it's being sent.
    stage: (sending ?? this.sending) ? stage ?? this.stage : null,
    progress: (sending ?? this.sending) ? progress ?? this.progress : null,
  );
}

/// A photo, video or document made ready on the phone, before it's
/// uploaded.
class PreparedMedia {
  const PreparedMedia({
    required this.kind,
    this.name,
    this.size,
    required this.ext,
    required this.contentType,
    this.bytes,
    this.file,
    this.thumb,
    this.preview,
    this.width,
    this.height,
    this.seconds,
  });

  final String kind;
  final String ext;
  final String contentType;

  /// A document's file name and size.
  final String? name;
  final int? size;

  /// The file: its bytes, or (a video on a phone) where it is.
  final Uint8List? bytes;
  final String? file;

  /// The small copy and the tiny preview (JPEG). A video's are of a still.
  final Uint8List? thumb;
  final Uint8List? preview;
  final int? width;
  final int? height;
  final int? seconds;

  /// What the message keeps, once uploaded to [path] and [thumbPath].
  Map<String, Object?> toJson(String path, String? thumbPath) => {
    'kind': kind,
    'path': path,
    'name': ?name,
    'size': ?size,
    'thumb': ?thumbPath,
    'w': ?width,
    'h': ?height,
    'seconds': ?seconds,
    if (preview != null) 'preview': base64Encode(preview!),
  };
}

/// Something that can't be sent, with what to tell the person.
class MediaRefused implements Exception {
  const MediaRefused(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Makes the three versions of a photo (see the top of this file).
Future<PreparedMedia> preparePhoto(XFile file) async =>
    _photo(await file.readAsBytes());

Future<PreparedMedia> _photo(Uint8List raw) async {
  final full = await _jpeg(raw, longest: 1600, quality: 82);
  final thumb = await _jpeg(raw, longest: 960, quality: 70);
  final tiny = await _jpeg(raw, longest: 24, quality: 50);
  return PreparedMedia(
    kind: 'photo',
    ext: 'jpg',
    contentType: 'image/jpeg',
    bytes: full.bytes,
    thumb: thumb.bytes,
    preview: tiny.bytes,
    width: full.width,
    height: full.height,
  );
}

/// A photo for profiles, posts and covers: the photo (at most 2000 pixels)
/// and a small copy (480) for wherever it's shown small. Both are written
/// fresh, so location and camera details don't come along.
Future<({Uint8List full, Uint8List small})> preparePublicPhoto(
  Uint8List raw,
) async {
  final full = await _jpeg(raw, longest: 2000, quality: 82);
  final small = await _jpeg(raw, longest: 480, quality: 75);
  return (full: full.bytes, small: small.bytes);
}

typedef _Jpeg = ({Uint8List bytes, int width, int height});

/// [raw] (any image the phone can open) as a JPEG whose longest side is at
/// most [longest]. Decoding is the phone's own (fast, and turns the photo
/// the right way up); the JPEG is written fresh, so nothing else in the
/// original (location, camera) comes along.
Future<_Jpeg> _jpeg(
  Uint8List raw, {
  required int longest,
  required int quality,
}) async {
  final ui.Codec codec;
  try {
    codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(raw),
      // Only the width is given, so the shape is kept whichever way the
      // photo is turned; the result is checked again when it's written.
      getTargetSize: (w, h) {
        final scale = longest / (w > h ? w : h);
        return ui.TargetImageSize(
          width: scale < 1 ? (w * scale).round().clamp(1, w) : null,
        );
      },
    );
  } catch (_) {
    throw const MediaRefused("That photo couldn't be opened.");
  }
  final frame = (await codec.getNextFrame()).image;
  final data = await frame.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  final width = frame.width, height = frame.height;
  frame.dispose();
  codec.dispose();
  if (data == null) throw const MediaRefused("That photo couldn't be opened.");
  return compute(_encode, (
    rgba: data.buffer.asUint8List(),
    width: width,
    height: height,
    longest: longest,
    quality: quality,
  ));
}

_Jpeg _encode(
  ({Uint8List rgba, int width, int height, int longest, int quality}) a,
) {
  var image = img.Image.fromBytes(
    width: a.width,
    height: a.height,
    bytes: a.rgba.buffer,
    numChannels: 4,
  );
  if (image.width > a.longest || image.height > a.longest) {
    image = image.width >= image.height
        ? img.copyResize(image, width: a.longest)
        : img.copyResize(image, height: a.longest);
  }
  // JPEG has no transparency: flatten onto white.
  final flat = img.Image(width: image.width, height: image.height)
    ..clear(img.ColorRgb8(255, 255, 255));
  img.compositeImage(flat, image);
  return (
    bytes: img.encodeJpg(flat, quality: a.quality),
    width: flat.width,
    height: flat.height,
  );
}

/// A document picked on the phone (or in a browser): sent as it is, if it's
/// a kind that can be sent and fits. [path], where it is on the phone, lets
/// a large file go without being read into memory first. [name]: its name
/// as the picker gives it.
Future<PreparedMedia> prepareDocument(
  XFile file, {
  String? path,
  String? name,
}) async {
  name = (name ?? file.name).trim();
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  final type = documentTypes[ext];
  if (type == null) {
    throw const MediaRefused(
      "That kind of file can't be sent. Send a PDF, Word, Excel, "
      'PowerPoint or text file.',
    );
  }
  final size = await file.length();
  if (size == 0) throw const MediaRefused('That file is empty.');
  if (size > maxFileBytes) {
    throw const MediaRefused(
      'That file is too large to send (the limit is 50 MB).',
    );
  }
  // Long names are shortened, keeping the extension.
  if (name.length > 120) name = '${name.substring(0, 110).trim()}….$ext';
  final onPhone = !kIsWeb && path != null && File(path).existsSync();
  return PreparedMedia(
    kind: 'file',
    ext: ext,
    contentType: type,
    file: onPhone ? path : null,
    bytes: onPhone ? null : await file.readAsBytes(),
    name: name,
    size: size,
  );
}

/// A voice clip just recorded: sent as it is. [path] is where it is on the
/// phone; on the web the recording comes as bytes.
Future<PreparedMedia> prepareAudio(
  XFile file, {
  String? path,
  required int seconds,
}) async {
  final name = (path ?? file.path).toLowerCase();
  final ext = name.endsWith('.webm')
      ? 'webm'
      : name.endsWith('.ogg')
      ? 'ogg'
      : 'm4a';
  final type = switch (ext) {
    'webm' => 'audio/webm',
    'ogg' => 'audio/ogg',
    _ => 'audio/mp4',
  };
  final size = await file.length();
  if (size == 0 || seconds < 1) {
    throw const MediaRefused('That recording is empty.');
  }
  if (size > maxFileBytes) {
    throw const MediaRefused('That recording is too long to send.');
  }
  final onPhone = !kIsWeb && path != null && File(path).existsSync();
  return PreparedMedia(
    kind: 'audio',
    ext: ext,
    contentType: type,
    file: onPhone ? path : null,
    bytes: onPhone ? null : await file.readAsBytes(),
    size: size,
    seconds: seconds,
  );
}

/// "2.4 MB", "320 KB".
String fileSize(int? bytes) {
  if (bytes == null) return '';
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).ceil()} KB';
}

/// One video at a time: the phone's compressor can't run two.
Future<void> _videoQueue = Future.value();

/// Makes a video smaller (on a phone) and takes a still from it. The still
/// comes first, through [onStill], so the chat can show the video at once;
/// [onStarted] says its turn has come (another may be ahead of it);
/// [onProgress] says how far making it smaller has got (0 to 1). [cancel]
/// stops it.
Future<PreparedMedia> prepareVideo(
  XFile file, {
  void Function(PreparedMedia still)? onStill,
  void Function()? onStarted,
  void Function(double done)? onProgress,
  SendCancel? cancel,
}) async {
  if (!kIsWeb && onStill != null) {
    try {
      final frame = await VideoCompress.getByteThumbnail(
        file.path,
        quality: 80,
      );
      if (frame != null) onStill(await _photo(frame));
    } catch (_) {
      // The chat shows a plain box until it's ready.
    }
  }
  final done = _videoQueue.then((_) {
    cancel?.check();
    onStarted?.call();
    return _video(file, onProgress: onProgress, cancel: cancel);
  });
  _videoQueue = done.then((_) {}, onError: (_) {});
  return done;
}

/// Phone videos already this small (and no larger than 1280 pixels) are sent
/// as they are: making them "smaller" would take time and save little.
const _smallVideoBytes = 8 * 1024 * 1024;

Future<PreparedMedia> _video(
  XFile file, {
  void Function(double done)? onProgress,
  SendCancel? cancel,
}) async {
  final name = file.name.toLowerCase();
  final ext = name.contains('.') ? name.split('.').last : 'mp4';
  if (kIsWeb) {
    // A browser can't make it smaller: sent as it is, if it fits.
    final size = await file.length();
    if (size > maxFileBytes) throw const MediaRefused(_tooBig);
    final bytes = await file.readAsBytes();
    await scrubVideo(
      length: bytes.length,
      read: (at, n) async => Uint8List.sublistView(bytes, at, at + n),
      write: (at, b) async => bytes.setRange(at, at + b.length, b),
    );
    final shape = await _webShape(file.path);
    if ((shape?.seconds ?? 0) > maxVideoSeconds) {
      throw const MediaRefused(_tooLong);
    }
    return PreparedMedia(
      kind: 'video',
      ext: ext == 'mov' ? 'mov' : (ext == 'webm' ? 'webm' : 'mp4'),
      contentType: switch (ext) {
        'mov' => 'video/quicktime',
        'webm' => 'video/webm',
        _ => 'video/mp4',
      },
      bytes: bytes,
      size: bytes.length,
      width: shape?.width,
      height: shape?.height,
      seconds: shape?.seconds,
    );
  }
  final info = await VideoCompress.getMediaInfo(file.path);
  final seconds = ((info.duration ?? 0) / 1000).round();
  if (seconds > maxVideoSeconds) throw const MediaRefused(_tooLong);
  final source = file.path.toLowerCase();
  final mov = source.endsWith('.mov');
  // A kind every phone and browser plays as it is.
  final playable = source.endsWith('.mp4') || source.endsWith('.m4v') || mov;
  final original = await File(file.path).length();
  final longest = math.max(info.width ?? 0, info.height ?? 0);
  // The picker's own copy is in the app's cache: copies go beside it.
  final tmp = File(file.path).parent.path;
  final stamp = DateTime.now().microsecondsSinceEpoch;

  // A copy of the original, which is never changed itself.
  Future<String> copy() async => (await File(
    file.path,
  ).copy('$tmp/chat_$stamp.${mov ? 'mov' : 'mp4'}')).path;

  String? path;
  if (playable && original <= _smallVideoBytes && longest <= 1280) {
    path = await copy();
  } else {
    final watching = VideoCompress.compressProgress$.subscribe(
      (p) => onProgress?.call((p / 100).clamp(0, 1).toDouble()),
    );
    final unhook = cancel?.whenCancelled(VideoCompress.cancelCompression);
    MediaInfo? out;
    try {
      out = await VideoCompress.compressVideo(
        file.path,
        quality: VideoQuality.Res960x540Quality,
        includeAudio: true,
      );
    } catch (_) {
      out = null;
    } finally {
      watching.unsubscribe();
      unhook?.call();
    }
    cancel?.check();
    path = out?.path;
    // Making it "smaller" made it larger (it was small already, sent from
    // another app, say): the original goes instead.
    if (path != null && playable) {
      final made = out?.filesize ?? await File(path).length();
      if (original <= made) path = await copy();
    }
    // The phone couldn't make it smaller (some phones can't, for some
    // videos): the original goes, if it fits.
    if (path == null) {
      if (!playable) {
        throw const MediaRefused("That video couldn't be prepared.");
      }
      if (original > maxFileBytes) throw const MediaRefused(_tooBig);
      path = await copy();
    }
  }
  final sendsOriginal = path.startsWith('$tmp/chat_$stamp');
  final size = await File(path).length();
  if (size > maxFileBytes) throw const MediaRefused(_tooBig);
  // The compressor keeps the original's details (on an iPhone, where it
  // was filmed): take them out.
  await scrubVideoFile(path);
  // A still for the chat, made into the small copy and tiny preview.
  PreparedMedia? still;
  try {
    final frame = await VideoCompress.getByteThumbnail(path, quality: 80);
    if (frame != null) still = await _photo(frame);
  } catch (_) {
    still = null;
  }
  final asMov = sendsOriginal && mov;
  return PreparedMedia(
    kind: 'video',
    ext: asMov ? 'mov' : 'mp4',
    contentType: asMov ? 'video/quicktime' : 'video/mp4',
    file: path,
    size: size,
    thumb: still?.thumb,
    preview: still?.preview,
    width: still?.width ?? info.width,
    height: still?.height ?? info.height,
    seconds: seconds,
  );
}

/// Sends [file] to a signed upload link (one that lasts two hours, so a
/// slow upload isn't refused when the sign-in it began with runs out),
/// saying how far it's got through [onProgress]. [cancel] stops it, and
/// it gives up when nothing has moved for 30 seconds.
Future<void> uploadToLink(
  Uri link,
  File file, {
  required String contentType,
  required String apiKey,
  String cacheControl = '31536000',
  void Function(double done)? onProgress,
  SendCancel? cancel,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  HttpClientRequest? request;
  Timer? stall;
  void watch() {
    stall?.cancel();
    stall = Timer(const Duration(seconds: 30), () {
      request?.abort(TimeoutException('The upload stopped moving.'));
    });
  }

  final unhook = cancel?.whenCancelled(
    () => request?.abort(const SendCancelled()),
  );
  try {
    final total = await file.length();
    watch();
    request = await client.openUrl('PUT', link);
    cancel?.check();
    request.headers
      ..set('apikey', apiKey)
      ..set(HttpHeaders.contentTypeHeader, contentType)
      ..set(HttpHeaders.cacheControlHeader, 'max-age=$cacheControl')
      ..set('x-upsert', 'false');
    request.contentLength = total;
    var sent = 0;
    await request.addStream(
      file.openRead().map((chunk) {
        sent += chunk.length;
        watch();
        onProgress?.call(total == 0 ? 1 : sent / total);
        return chunk;
      }),
    );
    final response = await request.close();
    watch();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode >= 300) {
      // Uploaded on an earlier try whose answer was lost.
      if (_alreadyThere(body)) return;
      throw StorageException(body, statusCode: '${response.statusCode}');
    }
  } catch (e) {
    if (cancel?.cancelled ?? false) throw const SendCancelled();
    rethrow;
  } finally {
    stall?.cancel();
    unhook?.call();
    client.close(force: true);
  }
}

/// Storage's answer when the file is there already.
bool _alreadyThere(String message) =>
    message.contains('"409"') ||
    message.contains('Duplicate') ||
    message.contains('already exists');

/// Whether a storage error means the file is there already (uploaded on an
/// earlier try).
bool alreadyUploaded(StorageException e) =>
    e.statusCode == '409' || _alreadyThere(e.message);

/// [scrubVideo] on a file on this phone.
@visibleForTesting
Future<void> scrubVideoFile(String path) async {
  final raf = await File(path).open(mode: FileMode.append);
  try {
    await scrubVideo(
      length: await raf.length(),
      read: (at, n) async {
        await raf.setPosition(at);
        return raf.read(n);
      },
      write: (at, b) async {
        await raf.setPosition(at);
        await raf.writeFrom(b);
      },
    );
  } finally {
    await raf.close();
  }
}

/// Takes a video's details (where it was filmed, the camera, its title)
/// out of an MP4 or QuickTime file, in place: the boxes that hold them are
/// blanked and renamed `free`, which players skip. Nothing else in the file
/// changes, not even its length.
@visibleForTesting
Future<void> scrubVideo({
  required int length,
  required Future<Uint8List> Function(int at, int n) read,
  required Future<void> Function(int at, Uint8List bytes) write,
}) async {
  const details = {'udta', 'meta', 'uuid'};
  const into = {'moov', 'trak'};
  final free = Uint8List.fromList('free'.codeUnits);
  Future<void> scan(int start, int end) async {
    var at = start;
    while (at + 8 <= end) {
      final head = await read(at, 16 <= end - at ? 16 : 8);
      final view = ByteData.sublistView(head);
      var size = view.getUint32(0);
      final type = String.fromCharCodes(head.sublist(4, 8));
      var header = 8;
      if (size == 1) {
        if (head.length < 16) return;
        size = view.getUint32(8) * 0x100000000 + view.getUint32(12);
        header = 16;
      } else if (size == 0) {
        size = end - at;
      }
      if (size < header || at + size > end) return;
      if (details.contains(type)) {
        await write(at + 4, free);
        // And blanked, so the details aren't left in the file either.
        for (var o = at + header; o < at + size; o += 65536) {
          final n = at + size - o < 65536 ? at + size - o : 65536;
          await write(o, Uint8List(n));
        }
      } else if (into.contains(type)) {
        await scan(at + header, at + size);
      }
      at += size;
    }
  }

  await scan(0, length);
}

const _tooLong = 'Videos can be up to 3 minutes long.';
const _tooBig = 'That video is too large to send (the limit is 50 MB).';

/// A browser video's size and length, read by loading it.
Future<({int width, int height, int seconds})?> _webShape(String url) async {
  final c = VideoPlayerController.networkUrl(Uri.parse(url));
  try {
    await c.initialize().timeout(const Duration(seconds: 8));
    return (
      width: c.value.size.width.round(),
      height: c.value.size.height.round(),
      seconds: c.value.duration.inSeconds,
    );
  } catch (_) {
    return null;
  } finally {
    unawaited(c.dispose());
  }
}

/// Short-lived links to chat files. Links asked for together go in one
/// request, so opening a chat with many photos costs one round trip.
abstract final class ChatFiles {
  static final _links = <String, ({String url, DateTime until})>{};
  static final _waiting = <String, List<Completer<String?>>>{};
  static Timer? _batch;

  /// The cache key for a file: the same however its link changes.
  static String key(String path) => 'chat/$path';

  /// A link to [path], or null when it can't be had (offline, or not
  /// allowed).
  static Future<String?> url(String path) {
    final known = _links[path];
    if (known != null && known.until.isAfter(DateTime.now())) {
      return Future.value(known.url);
    }
    final c = Completer<String?>();
    (_waiting[path] ??= []).add(c);
    _batch ??= Timer(const Duration(milliseconds: 40), _fetch);
    return c.future;
  }

  static Future<void> _fetch() async {
    _batch = null;
    final asked = Map.of(_waiting);
    _waiting.clear();
    if (asked.isEmpty) return;
    Map<String, String> got = {};
    try {
      final signed = await Supabase.instance.client.storage
          .from('chat')
          .createSignedUrlsResult(asked.keys.toList(), 3600);
      got = {
        for (final s in signed.whereType<SignedUrlSuccess>())
          s.path: s.signedUrl,
      };
    } catch (e) {
      debugPrint('Chat file links failed: $e');
    }
    // Used for up to 50 minutes of the hour they last.
    final until = DateTime.now().add(const Duration(minutes: 50));
    for (final MapEntry(key: path, value: waiting) in asked.entries) {
      final url = got[path];
      if (url != null) _links[path] = (url: url, until: until);
      for (final c in waiting) {
        c.complete(url);
      }
    }
  }
}
