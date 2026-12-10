// Writes a large test photo with a location in it (for qa/web/chat_media.mjs).
//   dart run tool/test_photo.dart <out.jpg>
import 'dart:io';

import 'package:image/image.dart' as img;

void main(List<String> args) {
  final photo = img.Image(width: 3000, height: 2000);
  for (var y = 0; y < photo.height; y++) {
    for (var x = 0; x < photo.width; x++) {
      photo.setPixelRgb(x, y, x * 255 ~/ 3000, y * 255 ~/ 2000, 140);
    }
  }
  photo.exif.gpsIfd['GPSLatitude'] = img.IfdValueRational(17, 1);
  photo.exif.gpsIfd['GPSLongitude'] = img.IfdValueRational(78, 1);
  photo.exif.imageIfd['Model'] = img.IfdValueAscii('TestCam GPS');
  File(args.first).writeAsBytesSync(img.encodeJpg(photo, quality: 92));
}
