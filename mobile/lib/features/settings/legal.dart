import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/nav_bar.dart';

part 'legal_text.dart';

enum LegalDoc {
  terms('Terms of Service'),
  privacy('Privacy Policy'),
  guidelines('Community and professional conduct'),
  blocking('How blocking works'),
  reporting('How reporting works'),
  authority('Acting for an organisation');

  const LegalDoc(this.title);
  final String title;
}

/// A short summary, then the full text. The text is in legal_text.dart,
/// generated from docs/legal/content.py.
class _Doc {
  const _Doc(this.version, this.summary, [this.sections = const []]);
  final String version;
  final List<String> summary;
  final List<(String, String)> sections;
}

/// A legal page, as a page of the router: from the sign-in screens a page
/// pushed outside it couldn't be closed (Android closed the whole app on
/// Back, and the back arrow did nothing).
void openLegal(BuildContext context, LegalDoc doc) =>
    GoRouter.of(context).push('/doc/${doc.name}');

class LegalScreen extends StatelessWidget {
  const LegalScreen(this.doc, {super.key});

  final LegalDoc doc;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          LargeTitle(doc.title),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: LegalDocBody(doc),
          ),
        ],
      ),
    );
  }
}

/// "Terms of Service · 1.0", In short and Full text (`Wp`).
class LegalDocBody extends StatelessWidget {
  const LegalDocBody(this.doc, {super.key});

  final LegalDoc doc;

  @override
  Widget build(BuildContext context) {
    final d = _docs[doc]!;
    final h = const TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${doc.title} · ${d.version}', style: AppText.meta),
        const SizedBox(height: 18),
        Text('In short', style: h),
        const SizedBox(height: 8),
        for (final (i, line) in d.summary.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8, left: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(
                  width: 14,
                  child: Text('•', style: TextStyle(fontSize: 15, height: 1.4)),
                ),
                Expanded(
                  child: Text(
                    line,
                    style: const TextStyle(fontSize: 15, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        if (d.sections.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Full text', style: h),
          const SizedBox(height: 8),
          for (final (title, body) in d.sections)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.text.withValues(alpha: 0.08),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(body, style: AppText.meta),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
