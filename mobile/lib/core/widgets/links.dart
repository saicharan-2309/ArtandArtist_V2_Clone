import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import 'nav_bar.dart';

/// Opens a web address in the phone's browser, or says why it couldn't.
Future<void> openLink(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  final ok =
      uri != null &&
      await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      ).catchError((_) => false);
  if (!ok && context.mounted) {
    showToast(context, "Couldn't open the link. Check the address.");
  }
}
