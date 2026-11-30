import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';

/// Sign-in, sign-up and the set-up steps on a desktop: the art and what Art
/// and Artist is about on the left, the form on the right at a phone's
/// width (the form is the same as on a phone).
class DesktopEntry extends StatefulWidget {
  const DesktopEntry({required this.art, required this.child, super.key});

  /// (image, title, line) for each message the left side cycles through.
  final List<(String, String, String)> art;
  final Widget child;

  @override
  State<DesktopEntry> createState() => _DesktopEntryState();
}

class _DesktopEntryState extends State<DesktopEntry> {
  static const _formWidth = 480.0;
  var _i = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted) setState(() => _i = (_i + 1) % widget.art.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final (image, title, line) = widget.art[_i];
    return ColoredBox(
      color: AppColors.bg,
      child: Row(
        children: [
          Expanded(
            child: ExcludeSemantics(
              // Material gives the text the app's font and no underline.
              child: Material(
                type: MaterialType.transparency,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 700),
                      child: Image.asset(
                        image,
                        key: ValueKey(image),
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x33000000),
                            Color(0x00000000),
                            Color(0xE6111111),
                          ],
                          stops: [0, 0.4, 1],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(56, 44, 56, 56),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Image.asset(
                                'assets/images/brand/logo.png',
                                height: 34,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 12),
                              const Text(
                                'Art and Artist',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 500),
                            // The old message fades out before the new one
                            // fades in, both on the same baseline.
                            switchInCurve: const Interval(0.5, 1),
                            switchOutCurve: const Interval(0.5, 1),
                            layoutBuilder: (current, previous) => Stack(
                              alignment: Alignment.bottomLeft,
                              children: [...previous, ?current],
                            ),
                            child: Column(
                              key: ValueKey(title),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 560,
                                  ),
                                  child: Text(
                                    title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 44,
                                      height: 1.1,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 520,
                                  ),
                                  child: Text(
                                    line,
                                    style: const TextStyle(
                                      color: Color(0xCCFFFFFF),
                                      fontSize: 18,
                                      height: 1.45,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 28),
                          Row(
                            children: [
                              for (var k = 0; k < widget.art.length; k++)
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  margin: const EdgeInsets.only(right: 8),
                                  width: k == _i ? 28 : 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: k == _i
                                        ? Colors.white
                                        : const Color(0x66FFFFFF),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: _formWidth,
            child: ClipRect(
              child: MediaQuery(
                data: media.copyWith(size: Size(_formWidth, media.size.height)),
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
