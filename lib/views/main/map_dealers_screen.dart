import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../../controllers/dealers_controller.dart';
import '../../core/api/api_client.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/utils/app_data.dart';
import '../../models/models.dart';
import '../../widgets/app_background.dart';
import 'map_screen.dart';
import '../../core/utils/responsive.dart';

/// Map with the "Dealers near you" sheet pulled up. Typing in the search box
/// looks through every open dealer by name, city or state; tapping one flies
/// the map to it.
class MapDealersScreen extends StatefulWidget {
  const MapDealersScreen({super.key});

  @override
  State<MapDealersScreen> createState() => _MapDealersScreenState();
}

class _MapDealersScreenState extends State<MapDealersScreen> {
  final _query = TextEditingController();
  Timer? _debounce;

  /// Results for the text in the box; null while the box is empty (the nearby list shows).
  List<Dealer>? _results;
  bool _searching = false;
  bool _failed = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    if (text.trim().isEmpty) {
      setState(() {
        _results = null;
        _searching = false;
        _failed = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(text));
  }

  Future<void> _run(String text) async {
    final ctrl = context.read<DealersController?>();
    if (ctrl == null) return;
    try {
      final found = await ctrl.search(text);
      // A slower, older search must not overwrite a newer one.
      if (!mounted || text != _query.text) return;
      setState(() {
        _results = found;
        _searching = false;
        _failed = false;
      });
    } on ApiException {
      if (!mounted || text != _query.text) return;
      setState(() {
        _searching = false;
        _failed = true;
      });
    }
  }

  void _open(Dealer dealer) {
    FocusScope.of(context).unfocus();
    context.read<DealersController?>()?.focusOn(dealer);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<DealersController?>();
    final live = ctrl?.client != null;
    final searching = _query.text.trim().isNotEmpty;
    final List<Dealer> dealers = searching ? (_results ?? const []) : (live ? ctrl!.dealers : const []);
    // (name, rating, wishlist items, distance) for the design data; (name, address, distance) when live.
    final rows = live || searching
        ? [for (final d in dealers) (d.name, d.address.isEmpty ? 'Dealer' : d.address, d.distance)]
        : [for (final (name, rating, items, distance) in AppData.shops) (name, '⭐ $rating · $items wishlist items', distance)];
    final found = live || searching ? '${rows.length} found' : '16 found';
    final String? emptyText = !(live || searching) || rows.isNotEmpty
        ? null
        : searching
        ? (_searching ? 'Searching…' : _failed ? "Couldn't search. Check your connection." : 'No open dealer matches "${_query.text.trim()}".')
        : ctrl!.loading
        ? 'Finding dealers…'
        : ctrl.located
        ? 'No dealers within 100 miles yet. Search by name, city or state above.'
        : 'No dealers listed yet.';

    return AppScaffold(
      contentWidth: ContentWidth.full,
      safeAreaTop: false,
      safeAreaBottom: false,
      body: Stack(
        children: [
          const Positioned.fill(child: MapScreen(showBack: true, showSearch: false)),
          Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: AppResponsive.overlayMaxWidth(context)),
              child: Container(
                height: 470.h,
                padding: EdgeInsets.fromLTRB(22.w, 12.h, 22.w, 16.h + navigationBarInset(context)),
                decoration: BoxDecoration(
                  color: AppColors.black,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44.w,
                        height: 5.h,
                        decoration: BoxDecoration(
                          color: const Color(0xFF4A4A4E),
                          borderRadius: BorderRadius.circular(3.r),
                        ),
                      ),
                    ),
                    SizedBox(height: 18.h),
                    _SearchBox(controller: _query, onChanged: _onChanged, enabled: live),
                    SizedBox(height: 18.h),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(searching ? 'Search results' : 'Dealers near you', style: AppText.h1.copyWith(fontSize: 20.sp)),
                        const Spacer(),
                        Text(found, style: AppText.bodyDim.copyWith(fontSize: 13.6.sp)),
                      ],
                    ),
                    SizedBox(height: 18.h),
                    if (emptyText != null)
                      Expanded(
                        child: Center(
                          child: Text(
                            emptyText,
                            textAlign: TextAlign.center,
                            style: AppText.bodyDim.copyWith(fontSize: 13.2.sp),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.separated(
                          padding: EdgeInsets.zero,
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount: rows.length,
                          separatorBuilder: (_, _) => SizedBox(height: 14.h),
                          itemBuilder: (context, i) {
                            final (name, detail, distance) = rows[i];
                            return _DealerRow(
                              name: name,
                              detail: distance.isEmpty ? detail : '$detail · $distance',
                              onTap: i < dealers.length ? () => _open(dealers[i]) : null,
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.onChanged, required this.enabled});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48.h,
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(Icons.search, size: 16.sp, color: AppColors.textSecondary),
          SizedBox(width: 10.w),
          Expanded(
            child: TextField(
              key: const Key('dealer-search'),
              controller: controller,
              enabled: enabled,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: AppText.body.copyWith(fontSize: 13.6.sp, color: AppColors.white),
              cursorColor: AppColors.white,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Search dealers by name, city or state',
                hintStyle: AppText.bodyDim.copyWith(fontSize: 12.8.sp),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                controller.clear();
                onChanged('');
              },
              child: Icon(Icons.close, size: 16.sp, color: AppColors.textSecondary),
            ),
        ],
      ),
    );
  }
}

class _DealerRow extends StatelessWidget {
  const _DealerRow({required this.name, required this.detail, this.onTap});

  final String name;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 88.h,
        padding: EdgeInsets.symmetric(horizontal: 14.w),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(15.r),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 58.w,
              height: 58.w,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: AppColors.redGradient,
                borderRadius: BorderRadius.circular(14.r),
              ),
              child: Icon(Icons.storefront_outlined, size: 20.8.sp, color: AppColors.white),
            ),
            SizedBox(width: 16.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.h4.copyWith(fontSize: 15.2.sp)),
                  SizedBox(height: 5.h),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyDim.copyWith(fontSize: 12.4.sp),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 19.2.sp, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
