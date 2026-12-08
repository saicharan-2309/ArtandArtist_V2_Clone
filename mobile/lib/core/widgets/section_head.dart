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
      child: SizedBox(
        height: onSeeAll == null ? 22 : 36,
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
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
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
