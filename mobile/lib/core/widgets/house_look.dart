import 'package:flutter/widgets.dart';

/// Marks a sheet opened while acting for a house (`.dhouse-sheet`):
/// fields and groups inside sit on the page colour with a hairline edge
/// instead of a grey fill.
class HouseLook extends InheritedWidget {
  const HouseLook({required super.child, super.key});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HouseLook>() != null;

  @override
  bool updateShouldNotify(HouseLook oldWidget) => false;
}
