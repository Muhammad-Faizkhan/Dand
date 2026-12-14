import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../../controllers/app_controller.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/layout.dart';
import '../../widgets/app_background.dart';
import '../../widgets/common.dart';
import '../../widgets/success_view.dart';

/// Buy Now, step 3. [orderId] comes from checkout.
class OrderPlacedScreen extends StatelessWidget {
  const OrderPlacedScreen({super.key, this.orderId});

  final int? orderId;

  @override
  Widget build(BuildContext context) {
    final item = context.read<CheckoutController>().item;
    return AppScaffold(
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(left: AppLayout.gutter, top: AppLayout.top(65)),
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Icon(Icons.arrow_back, size: 20.8.sp, color: AppColors.white),
            ),
          ),
          SuccessView(
            topSpace: 170,
            title: 'Order placed!',
            message: '${item?.name ?? 'Your chip'} is paid for.\n'
                '${item?.seller.name ?? 'The seller'} will ship it and add a tracking number.',
            details: [
              MapEntry(
                'Status',
                StatusBadge(
                  label: 'Paid',
                  background: AppColors.planBlue.withValues(alpha: 0.25),
                  textColor: const Color(0xFF7E97F0),
                  radius: 8.r,
                  fontSize: 15,
                  padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
                ),
              ),
              if (orderId != null)
                MapEntry('Order ID', Text('#DD-$orderId', style: AppText.h5.copyWith(fontSize: 13.6.sp))),
            ],
            secondaryFirst: false,
            primaryLabel: 'Track Order',
            onPrimary: orderId == null
                ? null
                : () => Navigator.pushReplacementNamed(context, AppRoutes.trackOrder, arguments: orderId),
            secondaryLabel: 'Back to Home',
            onSecondary: () => Navigator.pushNamedAndRemoveUntil(context, AppRoutes.main, (_) => false),
          ),
        ],
      ),
    );
  }
}
