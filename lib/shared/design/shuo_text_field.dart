import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'shuo_tokens.dart';

/// 烁悦纪 house text field.
///
/// Wraps [TextField] (and [TextFormField] when [formField] is true) with the
/// brand label stack: an overline label above the field, the input itself on a
/// sunken paper surface with a blush hairline, and an optional helper/error
/// line below. Input decoration still comes from the theme
/// (`inputDecorationTheme`) so focus, error and disabled states stay consistent
/// with any remaining stock fields during migration.
class ShuoTextField extends StatelessWidget {
  const ShuoTextField({
    super.key,
    this.controller,
    this.initialValue,
    this.label,
    this.hintText,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffixIcon,
    this.keyboardType,
    this.textInputAction,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.readOnly = false,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.focusNode,
    this.textStyle,
    this.formField = false,
    this.validator,
    this.fieldKey,
  });

  final TextEditingController? controller;
  final String? initialValue;
  final String? label;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final bool obscureText;
  final bool enabled;
  final bool autofocus;
  final bool readOnly;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final FocusNode? focusNode;

  /// Optional override for the input text style. When null the field uses the
  /// branded [ShuoTokens] body typography.
  final TextStyle? textStyle;

  /// When true the field is wrapped in a [TextFormField] so a surrounding
  /// [Form] can validate it. Use [validator] for the rules.
  final bool formField;
  final FormFieldValidator<String>? validator;
  final GlobalKey<FormFieldState<String>>? fieldKey;

  @override
  Widget build(BuildContext context) {
    final t = ShuoTokens.of(context);

    final input = formField
        ? TextFormField(
            key: fieldKey,
            controller: controller,
            initialValue: initialValue,
            focusNode: focusNode,
            enabled: enabled,
            autofocus: autofocus,
            readOnly: readOnly,
            obscureText: obscureText,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            textCapitalization: textCapitalization,
            inputFormatters: inputFormatters,
            maxLines: maxLines,
            minLines: minLines,
            maxLength: maxLength,
            onChanged: onChanged,
            onFieldSubmitted: onSubmitted,
            onTap: onTap,
            validator: validator,
            style: textStyle ??
                t.typography.body.copyWith(
                  color: enabled ? t.ink : t.inkMute.withValues(alpha: 0.6),
                ),
            decoration: _decoration(t),
          )
        : TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            autofocus: autofocus,
            readOnly: readOnly,
            obscureText: obscureText,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            textCapitalization: textCapitalization,
            inputFormatters: inputFormatters,
            maxLines: maxLines,
            minLines: minLines,
            maxLength: maxLength,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            onTap: onTap,
            style: textStyle ??
                t.typography.body.copyWith(
                  color: enabled ? t.ink : t.inkMute.withValues(alpha: 0.6),
                ),
            decoration: _decoration(t),
          );

    if (label == null && helperText == null && errorText == null) {
      return input;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: t.typography.overline.copyWith(
              color: enabled ? t.inkMute : t.inkMute.withValues(alpha: 0.5),
            ),
          ),
          SizedBox(height: t.spaceSm),
        ],
        input,
        if (errorText != null) ...[
          SizedBox(height: t.spaceXs + 2),
          Text(
            errorText!,
            style: t.typography.caption.copyWith(color: t.danger),
          ),
        ] else if (helperText != null) ...[
          SizedBox(height: t.spaceXs + 2),
          Text(
            helperText!,
            style: t.typography.caption.copyWith(
              color: t.inkMute.withValues(alpha: 0.9),
            ),
          ),
        ],
      ],
    );
  }

  InputDecoration _decoration(ShuoTokens t) {
    return InputDecoration(
      hintText: hintText,
      counterText: maxLength == null ? null : '',
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      isDense: true,
    );
  }
}
