import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'key_tap.dart';

/// Section title with an optional "See all" action (`.section-head`).
class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {this.onSeeAll, this.padded = true, super.key});

  final String title;
  final VoidCallback? onSeeAll;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: padded ? AppSpace.gutter : 0),
      // At least 22 tall (48 with a link, so "See all" is a full-size tap
      // target); taller when large system text needs it, never clipped.
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: onSeeAll == null ? 22 : 48),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: AppText.sectionTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (onSeeAll != null)
              Semantics(
                button: true,
                label: 'See all: $title',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: TapDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onSeeAll,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 14,
                      ),
                      child: Text('See all', style: AppText.sectionAction),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
