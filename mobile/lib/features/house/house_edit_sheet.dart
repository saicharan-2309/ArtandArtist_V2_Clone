import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart' show Media;
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/media_pick.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';

/// "Edit page" on a house's page: its logo, city, about line and website.
/// The name stays as it was verified.
Future<void> showEditHouseSheet(BuildContext context, String orgId) =>
    showAppSheet<void>(
      context,
      title: 'Edit page',
      tall: true,
      builder: (_) => _EditHouse(orgId: orgId, outer: context),
    );

class _EditHouse extends ConsumerStatefulWidget {
  const _EditHouse({required this.orgId, required this.outer});

  final String orgId;
  final BuildContext outer;

  @override
  ConsumerState<_EditHouse> createState() => _EditHouseState();
}

class _EditHouseState extends ConsumerState<_EditHouse> {
  late final Org _org = ref.read(catalogProvider).org(widget.orgId);
  late final _city = TextEditingController(text: _org.city);
  late final _about = TextEditingController(text: _org.about);
  late final _website = TextEditingController(text: _org.website);
  Media? _logo;

  @override
  void dispose() {
    for (final c in [_city, _about, _website]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _websiteError {
    final w = _website.text.trim();
    if (w.isEmpty || w.startsWith('https://')) return null;
    return 'Use a full web address starting with https://';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            OrgMark(_org.initials, logo: _logo ?? _org.logo, size: 72),
            const SizedBox(width: 16),
            AppButton(
              _logo == null && _org.logo == null ? 'Add logo' : 'Change logo',
              variant: ButtonVariant.outline,
              onTap: () async {
                final m = await pickPhoto(context, title: 'Add a logo');
                if (m != null && mounted) setState(() => _logo = m);
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'The name stays as Art and Artist verified it. To change it, contact support.',
          style: AppText.small,
        ),
        const SizedBox(height: 20),
        const FieldLabel('City'),
        AppField(controller: _city, hint: 'City'),
        const SizedBox(height: 16),
        const FieldLabel('About'),
        AppField(
          controller: _about,
          maxLines: 4,
          minLines: 2,
          maxLength: 300,
          hint: 'What the house makes',
        ),
        const SizedBox(height: 16),
        const FieldLabel('Website', optional: true),
        AppField(
          controller: _website,
          keyboardType: TextInputType.url,
          hint: 'https://',
          errorText: _websiteError,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 24),
        AppButton(
          'Save',
          size: ButtonSize.l,
          onTap: _websiteError != null || _city.text.trim().isEmpty
              ? null
              : () {
                  ref
                      .read(houseEditsProvider.notifier)
                      .save(
                        _org.copyWith(
                          city: _city.text.trim(),
                          about: _about.text.trim(),
                          website: _website.text.trim(),
                          logo: _logo,
                        ),
                        newLogo: _logo,
                      );
                  Navigator.pop(context);
                  showToast(widget.outer, 'Page updated');
                },
        ),
      ],
    );
  }
}
