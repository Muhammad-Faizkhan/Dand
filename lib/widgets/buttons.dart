import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../core/constants/app_colors.dart';
import '../core/constants/app_text_styles.dart';
import 'busy_tap.dart';

/// The primary red gradient CTA used across the whole app, glow included.
/// Shows a loader while the future returned by [onTap] runs.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onTap,
    this.height,
    this.enabled = true,
    this.radius,
    this.icon,
    this.textStyle,
    this.glow = true,
    this.gradient,
    this.glowColor,
    this.loading = false,
  });

  final String label;
  final TapAction? onTap;
  final double? height;
  final bool enabled;
  final double? radius;
  final Widget? icon;
  final TextStyle? textStyle;
  final bool glow;
  final Gradient? gradient;
  final Color? glowColor;

  /// Shows the loader for work that wasn't started by tapping this button.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius ?? 16.r);
    return BusyTap(
      onTap: enabled ? onTap : null,
      loading: loading,
      builder: (context, onTap, busy) => Opacity(
        opacity: enabled || busy ? 1 : 0.38,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: height ?? 56.h,
            decoration: BoxDecoration(
              gradient: gradient ?? AppColors.redGradient,
              borderRadius: r,
              boxShadow: glow && (enabled || busy)
                  ? [
                      BoxShadow(
                        color: (glowColor ?? AppColors.red).withValues(alpha: 0.35),
                        blurRadius: 26.r,
                        spreadRadius: -2,
                        offset: Offset(0, 8.h),
                      ),
                    ]
                  : null,
            ),
            child: Center(
              child: busy
                  ? ButtonSpinner(label: label)
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (icon != null) ...[icon!, SizedBox(width: 8.w)],
                        Text(label, style: textStyle ?? AppText.button),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Flat dark button with a hairline border ("I HAVE THIS", "Upload", ...).
/// Shows a loader while the future returned by [onTap] runs.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    this.onTap,
    this.height,
    this.radius,
    this.icon,
    this.color,
    this.borderColor,
    this.textStyle,
  });

  final String label;
  final TapAction? onTap;
  final double? height;
  final double? radius;
  final Widget? icon;
  final Color? color;
  final Color? borderColor;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    return BusyTap(
      onTap: onTap,
      builder: (context, onTap, busy) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: height ?? 56.h,
          decoration: BoxDecoration(
            color: color ?? AppColors.surface,
            borderRadius: BorderRadius.circular(radius ?? 16.r),
            border: Border.all(color: borderColor ?? AppColors.border, width: 1),
          ),
          child: Center(
            child: busy
                ? ButtonSpinner(label: label, color: textStyle?.color)
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null) ...[icon!, SizedBox(width: 8.w)],
                      Text(label, style: textStyle ?? AppText.button),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Round translucent icon button (back arrow, favourite, close).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size,
    this.iconSize,
    this.background,
    this.iconColor,
    this.border,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double? size;
  final double? iconSize;
  final Color? background;
  final Color? iconColor;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final s = size ?? 44.w;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          color: background ?? AppColors.surface,
          shape: BoxShape.circle,
          border: border != null ? Border.all(color: border!) : null,
        ),
        child: Icon(icon, size: iconSize ?? 21.sp, color: iconColor ?? AppColors.white),
      ),
    );
  }
}
