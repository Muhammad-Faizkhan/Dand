import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../core/constants/app_colors.dart';

/// The back arrow at the top of every inner page.
///
/// It takes only the icon's own space, so the page keeps its design spacing, but the enclosing
/// [BackArrowArea] (part of `AppScaffold`) answers taps anywhere in a [touchSize] square around it.
class BackArrow extends StatefulWidget {
  const BackArrow({super.key, this.icon = Icons.arrow_back, this.size, this.onTap});

  /// Smallest touch target, in real points: Apple asks for 44, Android for 48.
  static const double touchSize = 48;

  /// Add Item uses a close cross instead of the arrow.
  final IconData icon;

  /// Icon size; the design's 20.8 when null.
  final double? size;

  /// Defaults to leaving the page.
  final VoidCallback? onTap;

  @override
  State<BackArrow> createState() => _BackArrowState();
}

class _BackArrowState extends State<BackArrow> {
  Set<State>? _area;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final area = context.dependOnInheritedWidgetOfExactType<_BackArrowScope>()?.arrows;
    if (area == _area) return;
    _area?.remove(this);
    _area = area?..add(this);
  }

  @override
  void dispose() {
    _area?.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.icon == Icons.close ? 'Close' : 'Back',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap ?? () => Navigator.maybePop(context),
        child: Icon(widget.icon, size: widget.size ?? 20.8.sp, color: AppColors.white),
      ),
    );
  }
}

/// Sends taps that land near a [BackArrow] to it, before anything else in the page.
///
/// A widget can't normally be tapped outside its parent's bounds, or where a sibling such as a
/// full-page scroll view is stacked over it. Doing it here fixes both without moving the icon.
class BackArrowArea extends StatefulWidget {
  const BackArrowArea({super.key, required this.child});

  final Widget child;

  @override
  State<BackArrowArea> createState() => _BackArrowAreaState();
}

class _BackArrowAreaState extends State<BackArrowArea> {
  final Set<State> _arrows = Set.identity();

  @override
  Widget build(BuildContext context) {
    return _BackArrowScope(
      arrows: _arrows,
      child: _BackArrowHitTester(arrows: _arrows, child: widget.child),
    );
  }
}

class _BackArrowScope extends InheritedWidget {
  const _BackArrowScope({required this.arrows, required super.child});

  final Set<State> arrows;

  @override
  bool updateShouldNotify(_BackArrowScope oldWidget) => !identical(arrows, oldWidget.arrows);
}

class _BackArrowHitTester extends SingleChildRenderObjectWidget {
  const _BackArrowHitTester({required this.arrows, super.child});

  final Set<State> arrows;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBackArrowHitTester(arrows);

  @override
  void updateRenderObject(BuildContext context, _RenderBackArrowHitTester renderObject) => renderObject.arrows = arrows;
}

class _RenderBackArrowHitTester extends RenderProxyBox {
  _RenderBackArrowHitTester(this.arrows);

  Set<State> arrows;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final arrow in arrows) {
      final box = arrow.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final transform = box.getTransformTo(this);
      final center = MatrixUtils.transformPoint(transform, box.size.center(Offset.zero));
      // An arrow scrolled off the page is not tappable.
      if (!size.contains(center)) continue;
      final target = Rect.fromCenter(center: center, width: BackArrow.touchSize, height: BackArrow.touchSize);
      if (!target.contains(position)) continue;
      return result.addWithRawTransform(
        transform: Matrix4.tryInvert(transform),
        position: position,
        hitTest: (result, _) => box.hitTest(result, position: box.size.center(Offset.zero)),
      );
    }
    return super.hitTestChildren(result, position: position);
  }
}
