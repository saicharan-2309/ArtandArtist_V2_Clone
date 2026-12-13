import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:artonym/data/chat_media.dart';
import 'package:artonym/features/inbox/chat_media_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:supabase_flutter/supabase_flutter.dart' show StorageException;

void main() {
  testWidgets('a photo is made into three sizes, without its location', (
    tester,
  ) async {
    // A large photo from a phone, with where it was taken.
    final big = img.Image(width: 4000, height: 3000)
      ..clear(img.ColorRgb8(200, 120, 40));
    big.exif.gpsIfd['GPSLatitude'] = img.IfdValueRational(17, 1);
    big.exif.imageIfd['Model'] = img.IfdValueAscii('Phone X');
    final original = img.encodeJpg(big, quality: 95);
    expect(img.decodeJpg(original)!.exif.isEmpty, isFalse);

    final p = (await tester.runAsync(
      () => preparePhoto(XFile.fromData(original, name: 'big.jpg')),
    ))!;

    final full = img.decodeJpg(p.bytes!)!;
    final thumb = img.decodeJpg(p.thumb!)!;
    final tiny = img.decodeJpg(p.preview!)!;
    expect((full.width, full.height), (1600, 1200));
    expect((p.width, p.height), (1600, 1200));
    expect(thumb.width, 960);
    expect(tiny.width, 24);
    // Fits inside the message, as the database requires.
    expect(base64Encode(p.preview!).length, lessThan(4000));
    // Location and camera are gone.
    expect(full.exif.gpsIfd.isEmpty, isTrue);
    expect(full.exif.imageIfd['Model'], isNull);
    // Small enough for a slow network.
    expect(p.thumb!.length, lessThan(60 * 1024));

    final json = p.toJson('c/p/1.jpg', 'c/p/1_s.jpg');
    final back = ChatMedia.fromJson(json)!;
    expect(back.path, 'c/p/1.jpg');
    expect(back.thumb, 'c/p/1_s.jpg');
    expect(back.preview, p.preview);
    expect(back.aspect, closeTo(4 / 3, 0.001));
  });

  testWidgets('a portrait photo stays portrait', (tester) async {
    final tall = img.Image(width: 1000, height: 3000)
      ..clear(img.ColorRgb8(10, 10, 10));
    final p = (await tester.runAsync(
      () => preparePhoto(XFile.fromData(img.encodeJpg(tall), name: 'tall.jpg')),
    ))!;
    expect(p.width, 533);
    expect(p.height, inInclusiveRange(1599, 1600));
  });

  test('something that isn\'t a photo is refused', () async {
    expect(
      () => preparePhoto(XFile.fromData(utf8.encode('hello'), name: 'x.jpg')),
      throwsA(isA<MediaRefused>()),
    );
  });

  test("a video's details (where it was filmed) are taken out", () async {
    Uint8List box(String type, List<int> body) {
      final b = BytesBuilder()
        ..add((ByteData(4)..setUint32(0, body.length + 8)).buffer.asUint8List())
        ..add(type.codeUnits)
        ..add(body);
      return b.toBytes();
    }

    final where = box('©xyz', utf8.encode('+17.3850+078.4867/'));
    final video = [
      ...box('ftyp', utf8.encode('isom0000')),
      ...box('moov', [
        ...box('mvhd', List.filled(20, 1)),
        ...box('udta', where),
        ...box('trak', [
          ...box('tkhd', List.filled(12, 2)),
          ...box('meta', utf8.encode('com.apple.quicktime.location')),
        ]),
      ]),
      ...box('mdat', List.filled(64, 7)),
    ];
    final dir = await Directory.systemTemp.createTemp('scrub');
    final f = File('${dir.path}/v.mp4')..writeAsBytesSync(video);
    await scrubVideoFile(f.path);
    final out = f.readAsBytesSync();
    await dir.delete(recursive: true);

    final text = latin1.decode(out);
    expect(out.length, video.length);
    expect(text, isNot(contains('udta')));
    expect(text, isNot(contains('meta')));
    expect(text, isNot(contains('+17.3850')));
    expect(text, isNot(contains('location')));
    for (final kept in ['ftyp', 'moov', 'mvhd', 'trak', 'tkhd', 'mdat']) {
      expect(text, contains(kept));
    }
    expect('free'.allMatches(text).length, 2);
    // The picture and sound are untouched.
    expect(out.sublist(out.length - 64), List.filled(64, 7));
  });

  testWidgets('a profile or post photo gets a small copy, without location', (
    tester,
  ) async {
    final big = img.Image(width: 3000, height: 3000)
      ..clear(img.ColorRgb8(90, 90, 200));
    big.exif.gpsIfd['GPSLatitude'] = img.IfdValueRational(17, 1);
    final p = (await tester.runAsync(
      () => preparePublicPhoto(img.encodeJpg(big)),
    ))!;
    final full = img.decodeJpg(p.full)!;
    final small = img.decodeJpg(p.small)!;
    expect(full.width, 2000);
    expect(small.width, 480);
    expect(full.exif.gpsIfd.isEmpty, isTrue);
    expect(p.small.length, lessThan(p.full.length ~/ 4));
  });

  test(
    'a document keeps its name and size, and older apps see its name',
    () async {
      final bytes = Uint8List.fromList(utf8.encode('INT. STUDIO - NIGHT'));
      final doc = await prepareDocument(
        XFile.fromData(bytes),
        name: 'Scene 12.fountain',
      );
      expect(doc.kind, 'file');
      expect(doc.contentType, 'text/plain');
      expect(doc.bytes, bytes);
      final json = doc.toJson('chat/me/1.fountain', null);
      expect(json['name'], 'Scene 12.fountain');
      expect(json['size'], bytes.length);
      final media = ChatMedia.fromJson(json)!;
      expect(media.isFile, isTrue);
      expect(media.placeholder, '📄 Scene 12.fountain');
      expect(fileSize(2516582), '2.4 MB');
    },
  );

  test('only documents that can be sent are accepted', () async {
    final exe = XFile.fromData(Uint8List(10), name: 'setup.exe');
    expect(
      prepareDocument(exe, name: 'setup.exe'),
      throwsA(isA<MediaRefused>()),
    );
    final empty = XFile.fromData(Uint8List(0), name: 'notes.pdf');
    expect(
      prepareDocument(empty, name: 'notes.pdf'),
      throwsA(isA<MediaRefused>()),
    );
  });

  group('a file goes up by a signed link', () {
    late HttpServer server;
    late File file;
    final got = <String, Object?>{};
    var answer = (200, '{"Key":"chat/a.mp4"}');
    var slow = false;

    HttpOverrides? blocked;
    setUp(() async {
      // Widget tests stop real requests; these go to a server on this PC.
      blocked = HttpOverrides.current;
      HttpOverrides.global = null;
      got.clear();
      answer = (200, '{"Key":"chat/a.mp4"}');
      slow = false;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        got['method'] = req.method;
        got['apikey'] = req.headers.value('apikey');
        got['type'] = req.headers.contentType?.mimeType;
        got['token'] = req.uri.queryParameters['token'];
        var n = 0;
        try {
          await for (final chunk in req) {
            n += chunk.length;
            if (slow) await Future<void>.delayed(const Duration(seconds: 1));
          }
        } catch (_) {
          return;
        }
        got['bytes'] = n;
        req.response.statusCode = answer.$1;
        req.response.write(answer.$2);
        await req.response.close();
      });
      file = File('${Directory.systemTemp.createTempSync('up').path}/v.mp4')
        ..writeAsBytesSync(Uint8List(3 * 1024 * 1024));
    });
    tearDown(() async {
      HttpOverrides.global = blocked;
      await server.close(force: true);
    });

    Uri link() => Uri.parse(
      'http://127.0.0.1:${server.port}/object/upload/sign/chat/a.mp4?token=t1',
    );

    test('all of it, saying how far it has got', () async {
      final seen = <double>[];
      await uploadToLink(
        link(),
        file,
        contentType: 'video/mp4',
        apiKey: 'k',
        onProgress: seen.add,
      );
      expect(got['method'], 'PUT');
      expect(got['apikey'], 'k');
      expect(got['type'], 'video/mp4');
      expect(got['token'], 't1');
      expect(got['bytes'], 3 * 1024 * 1024);
      expect(seen.length, greaterThan(3));
      expect(seen.last, 1.0);
      expect(seen, orderedEquals([...seen]..sort()));
    });

    test(
      'already there (an earlier try whose answer was lost) is fine',
      () async {
        answer = (400, '{"statusCode":"409","error":"Duplicate"}');
        await uploadToLink(link(), file, contentType: 'video/mp4', apiKey: 'k');
      },
    );

    test('refused is an error (so the chat offers Retry)', () async {
      answer = (400, '{"statusCode":"403","error":"Unauthorized"}');
      await expectLater(
        uploadToLink(link(), file, contentType: 'video/mp4', apiKey: 'k'),
        throwsA(isA<StorageException>()),
      );
    });

    test('stopped part way', () async {
      slow = true;
      final cancel = SendCancel();
      Future<void>.delayed(const Duration(milliseconds: 300), cancel.cancel);
      await expectLater(
        uploadToLink(
          link(),
          file,
          contentType: 'video/mp4',
          apiKey: 'k',
          cancel: cancel,
        ),
        throwsA(isA<SendCancelled>()),
      );
    });
  });

  test('how far sending has got, in words', () {
    const v = ChatMedia(kind: 'video', sending: true);
    expect(sendState(v.copyWith(stage: SendStage.waiting)), 'Waiting…');
    expect(
      sendState(v.copyWith(stage: SendStage.preparing, progress: 0.4)),
      'Preparing 40%',
    );
    final up = v.copyWith(
      local: const PreparedMedia(
        kind: 'video',
        ext: 'mp4',
        contentType: 'video/mp4',
        size: 4 * 1024 * 1024,
      ),
      stage: SendStage.uploading,
      progress: 0.5,
    );
    expect(sendState(up), '2.0 MB of 4.0 MB');
    // Once it's sent, or failed, it's no longer anywhere.
    final failed = up.copyWith(sending: false, failed: true);
    expect((failed.stage, failed.progress), (null, null));
  });
}
