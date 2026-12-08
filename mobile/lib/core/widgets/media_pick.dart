import '../config/env.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/sample_data.dart';
import '../theme/tokens.dart';
import 'app_photo.dart';
import 'app_sheet.dart';
import 'group_list.dart';
import 'key_tap.dart';

/// Stills people can use while trying the app without their own photos.
const sampleStills = [
  'neela',
  'coastline',
  'backwaters',
  'salt2',
  'faultlines',
  'paperboats',
  'quiet',
  'neonmonsoon',
  'chai',
  'journalist',
  'homeloan',
  'saltwater',
];

final _picker = ImagePicker();

/// Asks where the photo comes from (gallery, camera or a sample) and returns
/// it. Signed in, the photo is uploaded when what uses it is saved.
Future<Media?> pickPhoto(
  BuildContext context, {
  String title = 'Add a photo',
}) async {
  final source = await showAppSheet<String>(
    context,
    title: title,
    builder: (sheet) => Group(
      children: [
        GroupRow(
          icon: LucideIcons.images,
          label: 'Choose from gallery',
          onTap: () => Navigator.pop(sheet, 'gallery'),
        ),
        GroupRow(
          icon: LucideIcons.camera,
          label: 'Take a photo',
          onTap: () => Navigator.pop(sheet, 'camera'),
        ),
        // The bundled stills are for trying the app with sample data.
        if (!Env.clerkConfigured)
          GroupRow(
            icon: LucideIcons.layoutGrid,
            label: 'Use a sample still',
            onTap: () => Navigator.pop(sheet, 'sample'),
          ),
      ],
    ),
  );
  if (source == null || !context.mounted) return null;
  if (source == 'sample') return _pickSample(context);
  try {
    final file = await _picker.pickImage(
      source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 82,
    );
    return file == null ? null : Media.file(_keep(file));
  } on Exception {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't open photos. Check the app's permission in Settings.",
          ),
        ),
      );
    }
    return null;
  }
}

/// A video from the gallery; its path, or null.
Future<String?> pickVideoFile(BuildContext context) async {
  try {
    final file = await _picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(minutes: 3),
    );
    return file == null ? null : _keep(file);
  } on Exception {
    return null;
  }
}

/// Several photos from the gallery at once (portfolio).
Future<List<Media>> pickPhotos(BuildContext context) async {
  try {
    final files = await _picker.pickMultiImage(
      maxWidth: 2000,
      imageQuality: 82,
      limit: 10,
    );
    return [for (final f in files) Media.file(_keep(f))];
  } on Exception {
    return const [];
  }
}

/// Where a picked file can be read later. In a browser the file is a
/// page-local address with no file name, so the name (and with it the
/// type) is kept after a `#`.
String _keep(XFile f) => kIsWeb ? '${f.path}#${f.name}' : f.path;

Future<Media?> _pickSample(BuildContext context) => showAppSheet<Media>(
  context,
  title: 'Sample stills',
  tall: true,
  builder: (sheet) => GridView.count(
    crossAxisCount: 3,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 6,
    crossAxisSpacing: 6,
    children: [
      for (final k in sampleStills)
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: TapDetector(
            onTap: () => Navigator.pop(sheet, Sample.media[k]),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.s),
              child: AppPhoto(Sample.media[k]),
            ),
          ),
        ),
    ],
  ),
);
