import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Reusable retro-styled text form field (MP-PM-03 Langkah 2).
class CustomTextField extends StatelessWidget {
  const CustomTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.prefixIcon,
    required this.validator,
    this.maxLength,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData prefixIcon;
  final String? Function(String?) validator;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: TextFormField(
        controller: controller,
        maxLength: maxLength,
        style: const TextStyle(
          fontFamily: 'monospace',
          color: AppTheme.textPrimary,
          fontSize: 14,
        ),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          labelStyle: const TextStyle(
            fontFamily: 'monospace',
            color: AppTheme.cyanAccent,
          ),
          hintStyle: TextStyle(
            fontFamily: 'monospace',
            color: AppTheme.textMuted.withValues(alpha: 0.7),
            fontSize: 12,
          ),
          prefixIcon: Icon(prefixIcon, color: AppTheme.cyanAccent),
          filled: true,
          fillColor: AppTheme.bgDark,
          enabledBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: AppTheme.panelBorder, width: 2),
          ),
          focusedBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: AppTheme.cyanAccent, width: 2),
          ),
          errorBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: AppTheme.redAccent, width: 2),
          ),
          focusedErrorBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: AppTheme.redAccent, width: 2),
          ),
        ),
        validator: validator,
      ),
    );
  }
}
