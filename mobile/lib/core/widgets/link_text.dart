import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/tokens.dart';
import 'key_tap.dart';
import 'links.dart';

final _linkPattern = RegExp(
  r'(?:https?://|www\.)[^\s<>]+',
  caseSensitive: false,
);

/// The web addresses in [text], each with the punctuation that ended the
/// sentence taken off ("see https://x.com/a." links to https://x.com/a).
List<({int start, int end, String url})> findLinks(String text) {
  final found = <({int start, int end, String url})>[];
  for (final m in _linkPattern.allMatches(text)) {
    var end = m.end;
    while (end > m.start && '.,;:!?)]}\'"'.contains(text[end - 1])) {
      end--;
    }
    final raw = text.substring(m.start, end);
    if (raw.length < 8) continue;
    found.add((
      start: m.start,
      end: end,
      url: raw.toLowerCase().startsWith('www.') ? 'https://$raw' : raw,
    ));
  }
  return found;
}

/// Text with its web addresses as tappable links.
class LinkText extends StatefulWidget {
  const LinkText(this.text, {super.key, this.style, this.maxLines});

  final String text;
  final TextStyle? style;
  final int? maxLines;

  @override
  State<LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<LinkText> {
  final _taps = <TapGestureRecognizer>[];

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final base = widget.style ?? DefaultTextStyle.of(context).style;
    final links = findLinks(widget.text);
    if (links.isEmpty) {
      return Text(widget.text, style: base, maxLines: widget.maxLines);
    }
    final spans = <InlineSpan>[];
    var at = 0;
    for (final l in links) {
      if (l.start > at) {
        spans.add(TextSpan(text: widget.text.substring(at, l.start)));
      }
      final tap = TapGestureRecognizer()
        ..onTap = () => openLink(context, l.url);
      _taps.add(tap);
      spans.add(
        TextSpan(
          text: widget.text.substring(l.start, l.end),
          recognizer: tap,
          semanticsLabel: 'Link ${l.url}',
          style: TextStyle(
            color: AppColors.link,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.link,
          ),
        ),
      );
      at = l.end;
    }
    if (at < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(at)));
    }
    return Text.rich(
      TextSpan(children: spans, style: base),
      maxLines: widget.maxLines,
      overflow: widget.maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}

class _Preview {
  const _Preview(this.url, this.title, this.site, this.image);

  final String url;
  final String title;
  final String site;
  final String image;
}

final _previews = <String, Future<_Preview?>>{};

Future<_Preview?> _fetchPreview(String url) {
  return _previews.putIfAbsent(url, () async {
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'link-preview',
        body: {'url': url},
      );
      final d = res.data;
      if (d is! Map || d['error'] != null) return null;
      final title = (d['title'] as String?) ?? '';
      final image = (d['image'] as String?) ?? '';
      if (title.isEmpty && image.isEmpty) return null;
      return _Preview(
        (d['url'] as String?) ?? url,
        title,
        (d['site'] as String?) ?? '',
        image,
      );
    } catch (_) {
      // Signed out, offline, or a page with nothing to show: no card.
      _previews.remove(url);
      return null;
    }
  });
}

/// A card for the page a link goes to: its picture, title and site.
class LinkPreview extends StatelessWidget {
  const LinkPreview(this.url, {super.key});

  final String url;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Preview?>(
      future: _fetchPreview(url),
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) return const SizedBox.shrink();
        return Semantics(
          button: true,
          label: 'Open link: ${p.title}',
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: TapDetector(
              onTap: () => openLink(context, p.url),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: AppDecor.card(radius: AppRadii.m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (p.image.isNotEmpty)
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: CachedNetworkImage(
                          imageUrl: p.image,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) =>
                              ColoredBox(color: AppColors.fill),
                          placeholder: (_, _) =>
                              ColoredBox(color: AppColors.fill),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (p.title.isNotEmpty)
                            Text(
                              p.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                              ),
                            ),
                          if (p.site.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                p.site,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.text3,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Text with tappable links and, under it, a card for the first link.
class LinkedText extends StatelessWidget {
  const LinkedText(this.text, {super.key, this.style, this.preview = true});

  final String text;
  final TextStyle? style;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final first = findLinks(text).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinkText(text, style: style),
        if (preview && first != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: LinkPreview(first.url),
          ),
      ],
    );
  }
}
