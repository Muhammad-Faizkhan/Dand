import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../core/constants/app_colors.dart';

/// A tap handler. When it returns a future, the control shows a loader until
/// the future finishes.
typedef TapAction = FutureOr<void> Function();

/// Tracks the work a tap starts: [builder] gets `busy: true` while it runs, and
/// further taps are ignored, so a slow request can't be sent twice.
///
/// The loader is hidden while another screen, sheet or dialog is on top. The
/// tap is then waiting for the user, not for the server.
class BusyTap extends StatefulWidget {
  const BusyTap({super.key, required this.onTap, required this.builder, this.loading = false});

  final TapAction? onTap;

  /// Shows the loader for work that wasn't started by this tap.
  final bool loading;
  final Widget Function(BuildContext context, VoidCallback? onTap, bool busy) builder;

  @override
  State<BusyTap> createState() => _BusyTapState();
}

class _BusyTapState extends State<BusyTap> {
  bool _running = false;

  Future<void> _run() async {
    final action = widget.onTap;
    if (_running || action == null) return;
    final work = action();
    if (work is! Future<void>) return;
    _running = true;
    if (mounted) setState(() {});
    try {
      await work;
    } finally {
      _running = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.loading || (_running && (ModalRoute.isCurrentOf(context) ?? true));
    return widget.builder(context, widget.onTap == null || busy ? null : _run, busy);
  }
}

/// The small spinner shown inside a busy control.
class ButtonSpinner extends StatelessWidget {
  const ButtonSpinner({super.key, this.size, this.color, this.label});

  final double? size;
  final Color? color;

  /// Read out by screen readers in place of the hidden text.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final s = size ?? 20.r;
    return SizedBox(
      width: s,
      height: s,
      child: CircularProgressIndicator(
        strokeWidth: s / 9,
        color: color ?? AppColors.white,
        semanticsLabel: label == null ? 'Loading' : '$label, loading',
      ),
    );
  }
}

/// A [GestureDetector] for text links and icons: [child] turns into a spinner
/// of the same footprint while the tap's work runs.
class LoadingTap extends StatelessWidget {
  const LoadingTap({super.key, required this.onTap, required this.child, this.behavior, this.color});

  final TapAction? onTap;
  final Widget child;
  final HitTestBehavior? behavior;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return BusyTap(
      onTap: onTap,
      builder: (context, onTap, busy) => GestureDetector(
        behavior: behavior,
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Visibility.maintain(visible: !busy, child: child),
            if (busy) ButtonSpinner(size: 14.r, color: color),
          ],
        ),
      ),
    );
  }
}

/// Dims the screen behind a loader while [work] runs. For requests sent after
/// a sheet or dialog has closed, when no button is left to show the loader.
Future<T> runWithLoader<T>(BuildContext context, Future<T> Function() work) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: Center(child: ButtonSpinner(size: 34.r)),
    ),
  );
  unawaited(navigator.push(route));
  try {
    return await work();
  } finally {
    if (route.isActive) navigator.removeRoute(route);
  }
}
