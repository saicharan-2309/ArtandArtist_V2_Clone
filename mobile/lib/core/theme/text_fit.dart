import 'package:flutter/widgets.dart';

/// How much bigger the phone's text setting makes text (1 = default, up to
/// the app's 1.15 limit). Fixed-height cards and rails grow by this, so
/// larger text never clips.
double textGrow(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(100) / 100;
