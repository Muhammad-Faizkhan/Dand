import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../core/constants/app_colors.dart';
import '../core/constants/app_text_styles.dart';
import '../models/models.dart';
import 'chip_image.dart';

/// The chip's photo; when the owner also saved the back, a tap turns it over
/// (client, Dec 2026: "make the chip flip or rotate by touching it").
class FlipChipImage extends StatefulWidget {
  const FlipChipImage(this.item, {super.key, this.alignment = Alignment.center});

  final ChipItem item;
  final Alignment alignment;

  @override
  State<FlipChipImage> createState() => _FlipChipImageState();
}

class _FlipChipImageState extends State<FlipChipImage> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _flip() => _turn.value > 0.5 ? _turn.reverse() : _turn.forward();

  @override
  Widget build(BuildContext context) {
    final front = ChipImage(widget.item, alignment: widget.alignment);
    final back = widget.item.backImageUrl;
    if (back == null) return front;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _flip,
      child: AnimatedBuilder(
        animation: _turn,
        builder: (context, _) {
          final showBack = _turn.value > 0.5;
          // The back is drawn turned round, so it reads the right way once flipped.
          final angle = (showBack ? _turn.value - 1 : _turn.value) * math.pi;
          return Stack(
            fit: StackFit.expand,
            children: [
              Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateY(angle),
                child: showBack
                    ? Image.network(back, key: const Key('chip-back'), fit: BoxFit.cover, alignment: widget.alignment, errorBuilder: (_, _, _) => front)
                    : front,
              ),
              Align(
                alignment: const Alignment(0, 0.45),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                  decoration: BoxDecoration(color: AppColors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(16.r)),
                  child: Text(
                    showBack ? 'Back · tap to flip' : 'Front · tap to flip',
                    style: AppText.button.copyWith(fontSize: 12.sp),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
