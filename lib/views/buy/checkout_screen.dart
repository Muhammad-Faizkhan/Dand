import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../../controllers/app_controller.dart';
import '../../controllers/user_controller.dart';
import '../../core/api/orders_api.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/layout.dart';
import '../../widgets/app_background.dart';
import '../../widgets/buttons.dart';
import '../../widgets/payment_widgets.dart';

/// Buy Now, step 2: review and pay by card (Stripe payment sheet).
class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({super.key});

  Future<void> _pay(BuildContext context, CheckoutController checkout) async {
    final client = context.read<UserController>().client;
    if (client == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final result = await checkout.pay(OrdersApi(client));
    if (!context.mounted) return;
    switch (result.outcome) {
      case PayOutcome.paid:
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.orderPlaced,
          (route) => route.settings.name == AppRoutes.main || route.isFirst,
          arguments: result.orderId,
        );
      case PayOutcome.cancelled:
        break;
      case PayOutcome.failed:
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.surfaceAlt,
            content: Text(result.message ?? 'Payment failed.', style: AppText.body.copyWith(fontSize: 12.8.sp)),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CheckoutController>(
      builder: (context, checkout, _) {
        String money(double v) => '\$${v.toStringAsFixed(2)}';
        final address = checkout.selectedAddress;
        return AppScaffold(
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: AppLayout.gutter),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: AppLayout.top(62)),
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Icon(Icons.arrow_back, size: 20.8.sp, color: AppColors.white),
                          ),
                          SizedBox(width: 16.w),
                          Text('Payment', style: AppText.h1.copyWith(fontSize: 20.5.sp)),
                        ],
                      ),
                      SizedBox(height: 24.h),
                      const BluePlanProgress(step: 1),
                      SizedBox(height: 26.h),
                      SummaryCard(
                        rows: [
                          MapEntry(checkout.item?.name ?? 'Chip', money(checkout.total)),
                          MapEntry('Seller', checkout.item?.seller.name ?? ''),
                          if (address != null) MapEntry('Ship to', '${address.city}, ${address.state}'),
                        ],
                        total: money(checkout.total),
                        totalColor: const Color(0xFF7E97F0),
                      ),
                      SizedBox(height: 22.h),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.lock_outline, size: 16.sp, color: AppColors.textSecondary),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: Text(
                              'Card payments are handled by Stripe. DAN D holds the money until you '
                              'confirm the chip arrived, then pays the seller. If the seller cancels '
                              'before shipping, you are refunded in full.',
                              style: AppText.bodyDim.copyWith(fontSize: 12.4.sp, height: 1.45),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 24.h),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(24.w, 0, 24.w, 30.h),
                child: PrimaryButton(
                  label: checkout.paying ? 'Processing…' : 'Pay ${money(checkout.total)}',
                  height: 56.h,
                  radius: 15.r,
                  gradient: AppColors.blueGradient,
                  glowColor: AppColors.planBlue,
                  enabled: !checkout.paying && address != null,
                  onTap: () => _pay(context, checkout),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
