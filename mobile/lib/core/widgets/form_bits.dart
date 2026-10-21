import 'package:flutter/material.dart';

import '../theme/tokens.dart';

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
      child: GestureDetector(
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
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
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
    super.key,
  });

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
      style: const TextStyle(fontSize: 17, height: 1.4),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: AppColors.text3),
        filled: true,
        fillColor: AppColors.fill,
        isDense: true,
        counterStyle: AppText.small,
        counterText: showCounter ? null : '',
        suffixIcon: suffix,
        errorText: errorText,
        errorMaxLines: 3,
        errorStyle: TextStyle(fontSize: 14, color: AppColors.danger),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.m),
          borderSide: BorderSide(color: AppColors.danger, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.m),
          borderSide: BorderSide(color: AppColors.danger, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.m),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.m),
          borderSide: BorderSide(color: AppColors.accent, width: 1.5),
        ),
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
    super.key,
  });

  final String label;
  final String? detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Inside a [Group] already, so no own background.
  final bool grouped;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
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
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.available,
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: AppColors.fillStrong,
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          ),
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
