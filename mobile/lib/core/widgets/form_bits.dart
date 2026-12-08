import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'house_look.dart';
import 'key_tap.dart';

/// Pill chip (`.chip`): solid ink when on, outlined when off.
class PillChip extends StatelessWidget {
  const PillChip({
    required this.label,
    required this.on,
    required this.onTap,
    this.bold = false,
    this.icon,
    super.key,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  /// Semi-bold label, as in form choices.
  final bool bold;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      label: label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: on ? AppColors.text : AppColors.bg,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(
                color: on ? AppColors.text : AppColors.fillStrong,
              ),
            ),
            // Hug the label: Wrap gives loose constraints up to full width.
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 16,
                    color: on ? AppColors.onText : AppColors.text,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
                    color: on ? AppColors.onText : AppColors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wrap of single-choice [PillChip]s.
class ChoicePills<T> extends StatelessWidget {
  const ChoicePills({
    required this.options,
    required this.value,
    required this.onChanged,
    required this.label,
    super.key,
  });

  final List<T> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final String Function(T) label;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          PillChip(
            label: label(o),
            on: o == value,
            bold: true,
            onTap: () => onChanged(o),
          ),
      ],
    );
  }
}

/// Small grey label above a field (`.field-label`).
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {this.optional = false, super.key});

  final String text;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
      child: Text.rich(
        TextSpan(
          text: text,
          children: [
            if (optional)
              TextSpan(
                text: ' (optional)',
                style: TextStyle(color: AppColors.text3),
              ),
          ],
        ),
        style: TextStyle(fontSize: 13, color: AppColors.text2),
      ),
    );
  }
}

/// Filled text field on the fill colour (`.field`).
class AppField extends StatelessWidget {
  const AppField({
    this.controller,
    this.hint,
    this.initialValue,
    this.onChanged,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.suffix,
    this.readOnly = false,
    this.onTap,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.sentences,
    this.errorText,
    this.showCounter = false,
    this.textAlign = TextAlign.start,
    this.fontSize = 17,
    this.obscureText = false,
    super.key,
  });

  final TextAlign textAlign;

  /// Hides what's typed (passwords).
  final bool obscureText;

  /// 17 (`--t-3`); the code input uses 26 (`.code-input`).
  final double fontSize;

  /// The prototype enforces limits silently; a few fields show the count.
  final bool showCounter;

  /// Shown under the field, which turns red (`aria-invalid`).
  final String? errorText;

  final TextEditingController? controller;
  final String? hint;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final Widget? suffix;
  final bool readOnly;
  final VoidCallback? onTap;
  final bool autofocus;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    final house = HouseLook.of(context);
    final radius = house ? 14.0 : AppRadii.m;
    return TextFormField(
      controller: controller,
      initialValue: controller == null ? initialValue : null,
      onChanged: onChanged,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      readOnly: readOnly,
      onTap: onTap,
      autofocus: autofocus,
      textCapitalization: textCapitalization,
      textAlign: textAlign,
      obscureText: obscureText,
      enableSuggestions: !obscureText,
      autocorrect: !obscureText,
      style: TextStyle(fontSize: fontSize, height: 1.4),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: AppColors.text3, fontSize: fontSize),
        filled: true,
        fillColor: house ? AppColors.surface : AppColors.fill,
        isDense: true,
        counterStyle: AppText.small,
        counterText: showCounter ? null : '',
        suffixIcon: suffix,
        errorText: errorText,
        errorMaxLines: 3,
        errorStyle: TextStyle(
          fontSize: 13,
          color: Color.lerp(AppColors.danger, AppColors.text, 0.2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.m),
          borderSide: BorderSide(color: AppColors.danger, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.m),
          borderSide: BorderSide(color: AppColors.danger, width: 1.5),
        ),
        // `.field` is 50 tall whatever the text size.
        contentPadding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: fontSize > 17 ? 8 : 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: house
              ? BorderSide(color: AppColors.hairline)
              : BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: house
              ? BorderSide(color: AppColors.hairline)
              : BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: AppColors.text, width: 1.5),
        ),
      ),
    );
  }
}

/// "This is a test version, so no email is sent. Use this code:" with a
/// tappable 246 810 (`.test-code`).
class TestCodeNote extends StatelessWidget {
  const TestCodeNote({
    required this.what,
    required this.code,
    required this.onUse,
    super.key,
  });

  /// "email" or "text message".
  final String what;
  final String code;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(AppRadii.m),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'This is a test version, so no $what is sent.',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' Use this code:'),
              ],
            ),
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              color: Color(0xFF3D2C00),
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: 'Use code ${code.split('').join(' ')}',
            excludeSemantics: true,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: onUse,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xD9FFFFFF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${code.substring(0, 3)} ${code.substring(3)}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1A1400),
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Text(
                        'Use code',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.action,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Label with a switch, on the fill colour (`.switch-row`).
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.detail,
    this.grouped = false,
    this.inset = 16,
    super.key,
  });

  /// Left padding; 0 on a flat page (`.dhouse-page`).
  final double inset;

  final String label;
  final String? detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Inside a [Group] already, so no own background.
  final bool grouped;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: EdgeInsets.fromLTRB(inset, 8, inset == 0 ? 0 : 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 17, height: 1.4)),
                if (detail != null) Text(detail!, style: AppText.meta),
              ],
            ),
          ),
          AppToggle(value: value, onChanged: onChanged, label: label),
        ],
      ),
    );
    if (grouped) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: row,
      );
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.m),
      ),
      child: row,
    );
  }
}

/// A validation message under a field or group (`.field-error`).
class FieldError extends StatelessWidget {
  const FieldError(this.text, {super.key});

  final String? text;

  @override
  Widget build(BuildContext context) {
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text!,
        style: TextStyle(fontSize: 14, height: 1.35, color: AppColors.danger),
      ),
    );
  }
}

/// `.toggle`: a 51×31 track, fill-strong off and green on, with a 27px
/// white knob that slides across.
class AppToggle extends StatelessWidget {
  const AppToggle({
    required this.value,
    required this.onChanged,
    this.label,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: label,
      button: true,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: Padding(
            // A 44-tall hit area around the 31-tall track.
            padding: const EdgeInsets.symmetric(vertical: 6.5),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 51,
              height: 31,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: value ? AppColors.available : AppColors.fillStrong,
                borderRadius: BorderRadius.circular(16),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 27,
                  height: 27,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x2E000000),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.seg`: a segmented choice on a 6% tint; the chosen one is raised.
class SegControl<T> extends StatelessWidget {
  const SegControl({
    required this.options,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.text.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final MapEntry(key: k, value: label) in options.entries)
            Expanded(
              child: Semantics(
                selected: k == value,
                button: true,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: TapDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(k),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 4,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: k == value ? AppColors.surface : null,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: k == value
                            ? const [
                                BoxShadow(
                                  color: Color(0x1F000000),
                                  blurRadius: 3,
                                  offset: Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: k == value ? AppColors.text : AppColors.text2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "To continue, add your name and your main craft." (`oc`); null when
/// nothing is missing.
String? missingHint(List<String> items) => switch (items.length) {
  0 => null,
  1 => 'To continue, add ${items.first}.',
  _ =>
    'To continue, add ${items.sublist(0, items.length - 1).join(', ')} and ${items.last}.',
};
