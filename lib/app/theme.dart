import 'package:flutter/material.dart';

/// Retro pixel-art color palette and reusable UI container widgets (MP-PM-02).
class AppTheme {
  AppTheme._();

  static const Color bgDark = Color(0xFF0D1017);
  static const Color panelDark = Color(0xFF161B26);
  static const Color panelBorder = Color(0xFF313B52);
  static const Color floorA = Color(0xFF1A202E);
  static const Color floorB = Color(0xFF1E2535);
  static const Color wallTop = Color(0xFF525E7D);
  static const Color wallBody = Color(0xFF333B52);
  static const Color wallShadow = Color(0xFF1C2130);

  static const Color cyanAccent = Color(0xFF4FC3F7);
  static const Color greenAccent = Color(0xFF4ADE80);
  static const Color amberAccent = Color(0xFFFBBF24);
  static const Color redAccent = Color(0xFFF87171);
  static const Color purpleAccent = Color(0xFFC084FC);
  static const Color orangeAccent = Color(0xFFFB923C);
  static const Color pinkAccent = Color(0xFFF472B6);

  static const Color textPrimary = Color(0xFFE8EDF5);
  static const Color textMuted = Color(0xFF94A3B8);

  /// Builds the global dark retro [ThemeData].
  static ThemeData buildTheme() {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bgDark,
      colorScheme: const ColorScheme.dark(
        primary: cyanAccent,
        secondary: amberAccent,
        surface: panelDark,
        error: redAccent,
      ),
      fontFamily: 'monospace',
      appBarTheme: const AppBarTheme(
        backgroundColor: panelDark,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: panelDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: panelBorder, width: 2),
        ),
      ),
    );
  }
}

/// Reusable crisp pixel-bordered container widget (MP-PM-02 Separation of Concerns).
class PixelPanel extends StatelessWidget {
  const PixelPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.borderColor = AppTheme.panelBorder,
    this.backgroundColor = AppTheme.panelDark,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color borderColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border.all(color: borderColor, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x80000000),
            offset: Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}

/// Crisp retro pixel-styled button (MP-PM-02 reusable widget).
class PixelButton extends StatelessWidget {
  const PixelButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.accentColor = AppTheme.cyanAccent,
    this.filled = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color accentColor;
  final bool filled;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final bg = !enabled
        ? const Color(0xFF171B24)
        : (filled ? accentColor.withValues(alpha: 0.22) : const Color(0xFF202737));
    final border = !enabled ? const Color(0xFF283042) : accentColor;
    final fg =
        !enabled ? AppTheme.textMuted.withValues(alpha: 0.5) : AppTheme.textPrimary;

    return Material(
      color: bg,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 18,
            vertical: compact ? 10 : 14,
          ),
          decoration: BoxDecoration(
            border: Border.all(color: border, width: 2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: compact ? 16 : 20, color: enabled ? accentColor : fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: compact ? 13 : 15,
                    letterSpacing: 0.8,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
