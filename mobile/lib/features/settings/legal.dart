import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/nav_bar.dart';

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

/// The prototype's drafts (`N4`): a short summary, then the full text.
class _Doc {
  const _Doc(this.version, this.summary, [this.sections = const []]);
  final String version;
  final List<String> summary;
  final List<(String, String)> sections;
}

const _docs = <LegalDoc, _Doc>{
  LegalDoc.terms: _Doc(
    'Draft 0.3',
    [
      'Art and Artist is for people and organisations who make films to find each other, work together and keep a true record of their work.',
      'You must be 18 or older and use your real identity.',
      'Credits on Art and Artist come from productions. You can accept or correct a credit, never create one for yourself.',
      'Anyone acting for a production house must be authorised by it and is responsible for what they publish for it.',
      'Art and Artist never charges anyone to apply for a role or audition, and doesn’t allow others to.',
    ],
    [
      (
        '1. Who can use Art and Artist',
        'Placeholder. Eligibility, age (18+ at launch), one account per person, accurate identity.',
      ),
      (
        '2. Your account and identities',
        'Placeholder. Personal account; acting for organisations you are authorised by; security of sign-in.',
      ),
      (
        '3. Credits and project records',
        'Placeholder. Production-issued credits, acceptance and correction, why accepted credits remain part of a project’s record.',
      ),
      (
        '4. Roles, interest and messages',
        'Placeholder. Posting roles, showing interest, no fees to apply, conduct in messages.',
      ),
      (
        '5. Content you share',
        'Placeholder. Ownership of your work, licence to display it on Art and Artist, removal.',
      ),
      (
        '6. Safety, reporting and enforcement',
        'Placeholder. Community guidelines, reports, warnings, removal, restriction, suspension, requesting a review.',
      ),
      (
        '7. Ending your account',
        'Placeholder. Deactivation, deletion, what remains (see Privacy Policy).',
      ),
      (
        '8. Changes to these terms',
        'Placeholder. How material changes are announced and when agreement is asked again.',
      ),
    ],
  ),
  LegalDoc.privacy: _Doc(
    'Draft 0.3',
    [
      'We collect what you give us (profile, work, messages) and basic usage data to run Art and Artist.',
      'Your phone number is used to verify and link invitations. It is never shown on your profile.',
      'Private project information stays with the production and the people it involves until the production shares it.',
      'You can download your data and delete your account. Accepted credits stay on the films they belong to, without a link to your profile.',
      'We never sell your personal data.',
    ],
    [
      (
        '1. What we collect',
        'Placeholder. Account, profile, work, messages, device and usage data, consent records.',
      ),
      (
        '2. Why we use it',
        'Placeholder. Running Art and Artist, matching, safety and moderation, communication you agree to.',
      ),
      (
        '3. Who can see what',
        'Placeholder. Public profile, private project associations, unaccepted credits, messages.',
      ),
      (
        '4. Phone numbers and invitations',
        'Placeholder. Verification and linking of production invitations; never public.',
      ),
      (
        '5. Keeping and deleting data',
        'Placeholder. Retention, 30-day deactivation, deletion, what remains as part of project records. Requires legal review, including applicable data protection law.',
      ),
      (
        '6. Your choices and rights',
        'Placeholder. Access, correction, download, deletion, marketing preferences, contact.',
      ),
    ],
  ),
  LegalDoc.guidelines: _Doc(
    'Draft 0.3',
    [
      'Be who you are. No fake profiles and no pretending to be a person or a production.',
      'No asking for money to apply, audition or be considered.',
      'No harassment, threats or unwanted advances, in public or in messages.',
      'Describe roles and projects honestly.',
      'Share only work you made or have the right to share.',
    ],
    [
      (
        'Why these rules exist',
        'Placeholder. Art and Artist works only if people can trust who they are dealing with.',
      ),
      (
        'What happens if rules are broken',
        'Placeholder. Warnings, content removal, restrictions, suspension; how to request a review.',
      ),
    ],
  ),
  LegalDoc.blocking: _Doc('Draft 0.3', [
    'Blocking hides you from each other: profiles, work, roles, search, interest and messages.',
    'They aren’t told.',
    'Shared credits stay on both profiles. Credits are a record, not a connection.',
    'Unblock any time from their page or Settings.',
  ], []),
  LegalDoc.reporting: _Doc('Draft 0.3', [
    'You can report a person, a production, a project, a role, a post or a message from its menu.',
    'Art and Artist’s team reviews reports, most within 24 hours, and urgent safety reports first.',
    'The person you report is never told who reported them.',
    'You’ll hear back when we’ve reviewed it. For privacy, we don’t share the exact action taken.',
  ], []),
  LegalDoc.authority: _Doc(
    'Draft 0.3',
    [
      'You confirm you’re authorised by the organisation to act for it on Art and Artist.',
      'What you publish for it (projects, roles, messages, credits) is on its behalf.',
      'The organisation can remove your access at any time. Your own profile and credits stay yours.',
    ],
    [('Responsibility and liability', 'Placeholder. Requires legal review.')],
  ),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: LegalDocBody(doc),
          ),
        ],
      ),
    );
  }
}

/// "Terms of Service · Draft 0.3", In short and Full text (`Wp`).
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
