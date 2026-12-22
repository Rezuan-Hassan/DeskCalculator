import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

enum KeyHapticType { light, medium }

class TactileKey extends StatefulWidget {
  const TactileKey({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.backgroundColor = AppColors.surface,
    this.pressedColor,
    this.borderRadius = 999,
    this.elevated = true,
    this.border,
    this.hapticType = KeyHapticType.light,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color backgroundColor;
  final Color? pressedColor;
  final double borderRadius;
  final bool elevated;
  final Border? border;
  final KeyHapticType hapticType;
  final EdgeInsetsGeometry padding;

  @override
  State<TactileKey> createState() => _TactileKeyState();
}

class _TactileKeyState extends State<TactileKey> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  void _triggerHaptic() {
    if (widget.hapticType == KeyHapticType.medium) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeBg = _pressed
        ? (widget.pressedColor ??
            Color.lerp(widget.backgroundColor, AppColors.primary, 0.06)!)
        : widget.backgroundColor;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: () {
        _triggerHaptic();
        widget.onTap();
      },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              HapticFeedback.heavyImpact();
              widget.onLongPress!();
            },
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 80),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          curve: Curves.easeOutCubic,
          padding: widget.padding,
          decoration: BoxDecoration(
            color: activeBg,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: widget.border ??
                (widget.elevated
                    ? Border.all(
                        color: AppColors.border.withValues(alpha: 0.45),
                        width: 0.8,
                      )
                    : null),
            boxShadow: widget.elevated && !_pressed
                ? const [
                    BoxShadow(
                      color: AppColors.shadow,
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: widget.child,
        ),
      ),
    );
  }
}
