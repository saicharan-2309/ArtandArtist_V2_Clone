import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';

/// Temporary stand-in for tabs that are not built yet.
class TabPlaceholder extends StatelessWidget {
  const TabPlaceholder(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.bg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.gutter,
            24,
            AppSpace.gutter,
            0,
          ),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
        ),
      ),
    );
  }
}
