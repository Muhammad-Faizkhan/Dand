import 'package:flutter/material.dart';
import '../core/constants/app_assets.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/responsive.dart';
import 'back_arrow.dart';
import 'responsive_layout.dart';

/// Space to leave at the bottom for Android's three-button navigation bar, which draws over the app.
///
/// The design frames already leave room for the 34 px home indicator, so an iPhone or Android's thin
/// gesture bar gets 0 and keeps the design spacing. It is 0 as well while the keyboard is open.
double navigationBarInset(BuildContext context) {
  final bottom = MediaQuery.paddingOf(context).bottom;
  return bottom > 34 ? bottom : 0;
}

/// The dark, red-grunge texture that sits behind every screen in the design.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child, this.overlay});

  final Widget child;
  final Color? overlay;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.background,
        image: DecorationImage(
          image: AssetImage(AppAssets.bgTexture),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
        ),
      ),
      child: overlay == null
          ? child
          : DecoratedBox(
              decoration: BoxDecoration(color: overlay),
              child: child,
            ),
    );
  }
}

/// Convenience scaffold: texture background + transparent chrome.
///
/// This is also where the app answers a viewport wider than a phone: the body
/// is held to [contentWidth] and centred, so a tablet gets margins and a
/// readable measure instead of a line of text running the full width of the
/// screen. The texture behind it stays full-bleed.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    this.drawer,
    this.extendBody = true,
    this.resizeToAvoidBottomInset = true,
    this.safeAreaTop = true,
    this.safeAreaBottom,
    this.contentWidth = ContentWidth.readable,
  });

  final Widget body;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;
  final Widget? drawer;
  final bool extendBody;
  final bool resizeToAvoidBottomInset;
  final bool safeAreaTop;

  /// Null keeps the body above Android's navigation bar when there is no [bottomNavigationBar].
  /// Screens that place their own bottom controls pass false.
  final bool? safeAreaBottom;

  /// How far the body may spread on a viewport wider than a phone. Screens
  /// that answer width with more columns pass [ContentWidth.wide]; full-bleed
  /// canvases such as the map pass [ContentWidth.full].
  final ContentWidth contentWidth;

  @override
  Widget build(BuildContext context) {
    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: extendBody,
        resizeToAvoidBottomInset: resizeToAvoidBottomInset,
        drawer: drawer,
        drawerScrimColor: const Color(0x99000000),
        floatingActionButton: floatingActionButton,
        floatingActionButtonLocation: floatingActionButtonLocation,
        bottomNavigationBar: bottomNavigationBar,
        body: BackArrowArea(
          child: SafeArea(
            top: safeAreaTop,
            bottom: safeAreaBottom ?? (bottomNavigationBar == null && navigationBarInset(context) > 0),
            child: ResponsiveCanvas(width: contentWidth, child: body),
          ),
        ),
      ),
    );
  }
}
