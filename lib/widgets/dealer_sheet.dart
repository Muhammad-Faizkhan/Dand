import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../controllers/dealers_controller.dart';
import '../core/constants/app_colors.dart';
import '../core/constants/app_text_styles.dart';
import '../core/utils/responsive.dart';
import '../core/utils/route_math.dart';
import '../models/models.dart';
import 'dealer_pin.dart';

/// Opens [uri] in Maps, the phone or the browser, and says so when it can't.
Future<void> openExternal(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // Reported below.
  }
  if (!opened) messenger?.showSnackBar(const SnackBar(content: Text("Couldn't open that on this device.")));
}

/// Tapping a dealer on the map (client, Dec 2026): directions from here, add it
/// to a route with other dealers, call, or open its website.
class DealerSheet extends StatelessWidget {
  const DealerSheet({super.key, required this.dealer});

  final Dealer dealer;

  static Future<void> show(BuildContext context, Dealer dealer) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.sheet,
    constraints: BoxConstraints(maxWidth: AppResponsive.overlayMaxWidth(context)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24.r))),
    builder: (_) => DealerSheet(dealer: dealer),
  );

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<DealersController>();
    final inRoute = ctrl.isStop(dealer);
    final full = !inRoute && ctrl.stops.length >= DealersController.maxStops;
    final phone = dealer.phone, website = Uri.tryParse(dealer.website ?? '');
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(22.w, 22.h, 22.w, 18.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CustomPaint(size: DealerPinStyle.size, painter: DealerPinPainter(style: DealerPinStyle.of(dealer), boutique: dealer.boutique, checkedIn: dealer.checkedIn)),
                SizedBox(width: 14.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(dealer.displayName, style: AppText.h2.copyWith(fontSize: 17.sp)),
                      SizedBox(height: 4.h),
                      Text(
                        [dealer.address, dealer.distance].where((s) => s.isNotEmpty).join(' · '),
                        style: AppText.bodyDim.copyWith(fontSize: 13.sp),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 18.h),
            _Action(
              icon: Icons.directions_outlined,
              label: 'Directions from my location',
              onTap: () => openExternal(context, googleRouteUri(stops: [LatLng(dealer.lat, dealer.lng)])!),
            ),
            _Action(
              icon: inRoute ? Icons.remove_road_outlined : Icons.add_road_outlined,
              label: inRoute ? 'Remove from my route' : full ? 'Route is full (${DealersController.maxStops} stops)' : 'Add to my route',
              onTap: full
                  ? null
                  : () {
                      ctrl.toggleStop(dealer);
                      Navigator.pop(context);
                    },
            ),
            if (phone != null && phone.isNotEmpty)
              _Action(icon: Icons.call_outlined, label: 'Call $phone', onTap: () => openExternal(context, Uri(scheme: 'tel', path: phone.replaceAll(' ', '')))),
            if (website != null && website.scheme.startsWith('http'))
              _Action(icon: Icons.language, label: 'Website', onTap: () => openExternal(context, website)),
          ],
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          margin: EdgeInsets.only(bottom: 10.h),
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 15.h),
          decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14.r)),
          child: Row(
            children: [
              Icon(icon, size: 19.sp, color: AppColors.white),
              SizedBox(width: 14.w),
              Expanded(child: Text(label, style: AppText.h4.copyWith(fontSize: 14.4.sp))),
            ],
          ),
        ),
      ),
    );
  }
}
