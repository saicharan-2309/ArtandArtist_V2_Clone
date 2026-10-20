import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/nav_bar.dart';

enum LegalDoc {
  terms('Terms of Service'),
  privacy('Privacy Policy'),
  guidelines('Community guidelines'),
  blocking('How blocking works'),
  reporting('How reporting works');

  const LegalDoc(this.title);
  final String title;
}

/// Plain-language summaries. The full documents replace these before launch.
const _docs = <LegalDoc, List<(String, String)>>{
  LegalDoc.terms: [
    (
      'Who can join',
      'People who work in film, TV and theatre, and the production houses that hire them. You must be 18 or over.',
    ),
    (
      'Your profile is yours',
      'You own your work and your words. You give us permission to show them on Art and Artist so others can find you.',
    ),
    (
      'Credits are a record',
      "A credit appears only when a production issues it and you accept it. Neither side can edit the other's record.",
    ),
    (
      'No fees to apply',
      'Nobody may charge you to apply for a role or to audition. Report anyone who asks.',
    ),
    (
      'Ending your account',
      'You can delete your account at any time from Settings. We may suspend accounts that break these terms.',
    ),
  ],
  LegalDoc.privacy: [
    (
      'What we collect',
      'Your profile, the work you upload, your messages, and basic device information to keep your account secure.',
    ),
    (
      'What others see',
      'Your public profile and accepted credits. Your phone number and email are never shown to other people.',
    ),
    (
      'Productions',
      'When you show interest in a role, that production sees your profile, credits and work, and any answers you send.',
    ),
    (
      'Your controls',
      'Hide yourself from search, choose who can message you, and download or delete your data from Settings.',
    ),
  ],
  LegalDoc.guidelines: [
    (
      'Be accurate',
      'List only work you did, in the role you did it. Credits are checked by productions for a reason.',
    ),
    (
      'Be respectful',
      'No harassment, threats or unwanted advances, in public or in messages.',
    ),
    (
      'Keep it safe',
      'Never ask for money to apply or audition. Meet in professional settings and tell someone where you are going.',
    ),
    (
      'Respect work',
      'Share only work you made or have the right to show, and credit the people you made it with.',
    ),
  ],
  LegalDoc.blocking: [
    (
      'What changes',
      "You won't see each other's profile, work or roles, and neither of you can message the other.",
    ),
    (
      'What stays',
      'Credits you share stay on both profiles. They are a record of the work, not a connection.',
    ),
    (
      "They aren't told",
      'Blocking is silent. You can unblock from their page or from Settings at any time.',
    ),
  ],
  LegalDoc.reporting: [
    (
      'What to report',
      'Fake profiles, requests for money, harassment, misleading roles, and stolen work.',
    ),
    (
      'What happens next',
      'Our team reviews reports within 24 hours. The person is not told who reported them.',
    ),
    (
      'In danger?',
      'If you are in immediate danger, contact local emergency services first.',
    ),
  ],
};

void openLegal(BuildContext context, LegalDoc doc) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => LegalScreen(doc)));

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
          for (final (h, b) in _docs[doc]!)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
                AppSpace.gutter,
                22,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(h, style: AppText.sectionTitle),
                  const SizedBox(height: 6),
                  Text(b, style: const TextStyle(fontSize: 16, height: 1.5)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
