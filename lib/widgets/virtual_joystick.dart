import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../game/input/joystick_input.dart';

/// Touch-friendly retro virtual joystick widget wired directly to [JoystickInput].
class VirtualJoystickWidget extends StatefulWidget {
  const VirtualJoystickWidget({
    super.key,
    required this.controller,
    this.size = 118,
  });

  final JoystickInput controller;
  final double size;

  @override
  State<VirtualJoystickWidget> createState() => _VirtualJoystickWidgetState();
}

class _VirtualJoystickWidgetState extends State<VirtualJoystickWidget> {
  void _handleLocalPosition(Offset localPos) {
    final center = Offset(widget.size / 2, widget.size / 2);
    final maxRadius = widget.size * 0.36;
    final delta = localPos - center;
    widget.controller.updateFromOffset(delta.dx, delta.dy, maxRadius);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final raw = widget.controller.rawKnobOffset;
        final maxRadius = widget.size * 0.36;
        final knobOffset = Offset(raw.dx * maxRadius, raw.dy * maxRadius);
        final knobSize = widget.size * 0.36;

        return GestureDetector(
          onPanStart: (d) => _handleLocalPosition(d.localPosition),
          onPanUpdate: (d) => _handleLocalPosition(d.localPosition),
          onPanEnd: (_) => widget.controller.reset(),
          onPanCancel: widget.controller.reset,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF151B28),
              border: Border.all(color: AppTheme.panelBorder, width: 2.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  offset: Offset(2, 2),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Crosshair ticks
                Container(
                  width: widget.size * 0.65,
                  height: 1.5,
                  color: AppTheme.panelBorder.withValues(alpha: 0.5),
                ),
                Container(
                  width: 1.5,
                  height: widget.size * 0.65,
                  color: AppTheme.panelBorder.withValues(alpha: 0.5),
                ),
                // Movable knob
                Transform.translate(
                  offset: knobOffset,
                  child: Container(
                    width: knobSize,
                    height: knobSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: raw.isZero
                          ? const Color(0xFF2B354B)
                          : AppTheme.cyanAccent.withValues(alpha: 0.85),
                      border: Border.all(
                        color: raw.isZero
                            ? AppTheme.cyanAccent.withValues(alpha: 0.5)
                            : Colors.white,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
