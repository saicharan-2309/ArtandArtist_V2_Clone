import 'dart:io';

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// A bundled image reference with an optional fallback, mirroring the
/// prototype's `{src, fallback}` media objects.
class Media {
  const Media(this.path, {this.fallback}) : file = null;

  /// A photo picked from the phone (absolute file path).
  const Media.file(String this.file) : path = '', fallback = null;

  /// Path under `assets/images/` without extension, e.g. `covers/neela`.
  final String path;
  final String? fallback;
  final String? file;

  static String asset(String path) {
    final ext = switch (path) {
      _ when path.startsWith('tiles/') => 'webp',
      _ when path.startsWith('crafts/') || path == 'brand/logo' => 'png',
      _ => 'jpg',
    };
    return 'assets/images/$path.$ext';
  }
}

/// Cover-fit photo that falls back to [Media.fallback], then to a flat fill.
class AppPhoto extends StatelessWidget {
  const AppPhoto(
    this.media, {
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    super.key,
  });

  final Media? media;
  final BoxFit fit;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(color: AppColors.photo);
    final m = media;
    if (m == null) return placeholder;
    if (m.file != null) {
      return Image.file(
        File(m.file!),
        fit: fit,
        alignment: alignment,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder,
      );
    }

    Widget image(String path, Widget Function() onError) => Image.asset(
      Media.asset(path),
      fit: fit,
      alignment: alignment,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => onError(),
    );

    return image(
      m.path,
      () => m.fallback == null
          ? placeholder
          : image(m.fallback!, () => placeholder),
    );
  }
}

/// Circular person photo, or initials on a soft fill when there is none.
class Avatar extends StatelessWidget {
  const Avatar(
    this.media, {
    this.size = 40,
    this.initials = '',
    this.alignment = Alignment.center,
    super.key,
  });

  /// Where the photo sits in the circle ("Reposition photo").
  final Alignment alignment;

  final Media? media;
  final double size;
  final String initials;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: media != null
            ? AppPhoto(media, alignment: alignment)
            : ColoredBox(
                color: AppColors.tint,
                child: Center(
                  child: Text(
                    initials,
                    style: TextStyle(
                      fontSize: size * 0.36,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text2,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
