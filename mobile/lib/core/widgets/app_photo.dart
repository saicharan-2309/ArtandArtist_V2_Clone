import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../config/env.dart';
import '../theme/tokens.dart';

/// A bundled image reference with an optional fallback, mirroring the
/// prototype's `{src, fallback}` media objects.
class Media {
  const Media(this.path, {this.fallback}) : file = null, stored = null;

  /// A photo picked from the phone (absolute file path).
  const Media.file(String this.file)
    : path = '',
      fallback = null,
      stored = null;

  /// A photo in storage, by its path in the `media` bucket.
  const Media.stored(String this.stored)
    : path = '',
      fallback = null,
      file = null;

  /// Path under `assets/images/` without extension, e.g. `covers/neela`.
  final String path;
  final String? fallback;
  final String? file;
  final String? stored;

  /// Where a stored photo is served from.
  static String url(String stored) =>
      '${Env.supabaseUrl}/storage/v1/object/public/media/$stored';

  /// Its small copy (480 pixels), uploaded beside it since update 1.1.
  /// Older photos have none: the photo itself is shown instead.
  static String small(String stored) =>
      url(stored.replaceFirst(RegExp(r'\.\w+$'), '_s.jpg'));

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
    if (m.stored case final stored?) {
      Widget photo(String url, {Widget? onError}) => CachedNetworkImage(
        imageUrl: url,
        fit: fit,
        alignment: alignment,
        width: double.infinity,
        height: double.infinity,
        fadeInDuration: const Duration(milliseconds: 150),
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => onError ?? placeholder,
      );
      // Shown small (an avatar, a tile, a card): the small copy, a tenth
      // of the download, so it appears quickly on a slow network.
      return LayoutBuilder(
        builder: (context, box) {
          final px = box.maxWidth.isFinite
              ? box.maxWidth * MediaQuery.devicePixelRatioOf(context)
              : double.infinity;
          if (px <= 480 * 1.25) {
            return photo(
              Media.small(stored),
              onError: photo(Media.url(stored)),
            );
          }
          return photo(Media.url(stored));
        },
      );
    }
    if (m.file != null) {
      // In a browser a picked photo is a page-local web address.
      if (kIsWeb) {
        return Image.network(
          m.file!,
          fit: fit,
          alignment: alignment,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => placeholder,
        );
      }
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

    // Nothing chosen (a role, project or event without a picture): a quiet
    // illustration on the fill, so it reads as "no picture", not "broken".
    if (m.path.isEmpty) {
      return ColoredBox(
        color: AppColors.photo,
        child: LayoutBuilder(
          builder: (context, box) {
            final side = (box.biggest.shortestSide * 0.42).clamp(20.0, 140.0);
            return Center(
              child: Opacity(
                opacity: 0.55,
                child: Image.asset(
                  Media.asset('crafts/clapper'),
                  width: side,
                  height: side,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            );
          },
        ),
      );
    }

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
