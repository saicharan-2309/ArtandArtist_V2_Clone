import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';

/// Five stars with a partial gold fill, e.g. 3.5 (`.stars`).
class StarRating extends StatelessWidget {
  const StarRating(
    this.value, {
    this.size = 14,
    this.color,
    this.empty = const Color(0x2906141B),
    super.key,
  });

  final double value;
  final double size;

  /// Filled stars; the theme's star gold when null.
  final Color? color;

  /// Unfilled stars (lighter over photos).
  final Color empty;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: size, height: 1, letterSpacing: 0);
    const stars = '★★★★★';
    return Semantics(
      label: '${value % 1 == 0 ? value.toInt() : value} out of 5 stars',
      excludeSemantics: true,
      child: Stack(
        children: [
          Text(stars, style: style.copyWith(color: empty)),
          ClipRect(
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: (value / 5).clamp(0, 1),
              child: Text(
                stars,
                style: style.copyWith(color: color ?? AppColors.star),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Blue verified tick shown after production house names (`.verified`).
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({this.size = 14, this.color, super.key});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Verified',
    child: Icon(
      LucideIcons.badgeCheck,
      size: size,
      color: color ?? AppColors.verified,
    ),
  );
}
