import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'dart:io' show Platform;

import '../../controllers/app_controller.dart';
import '../../controllers/store_controller.dart';
import '../../controllers/user_controller.dart';
import '../../core/api/api_client.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/legal_links.dart';
import '../../models/models.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/layout.dart';
import '../../widgets/api_feedback.dart';
import '../../widgets/app_background.dart';
import '../../widgets/buttons.dart';
import '../../widgets/payment_widgets.dart';

class PlanPaymentScreen extends StatefulWidget {
  const PlanPaymentScreen({super.key, this.plan});

  /// The API plan being bought; null shows the seeded Silver checkout.
  final PlanModel? plan;

  @override
  State<PlanPaymentScreen> createState() => _PlanPaymentScreenState();
}

class _PlanPaymentScreenState extends State<PlanPaymentScreen> {
  int _selected = 0;
  bool _paying = false;

  /// A real plan on an iPhone or Android phone: bought through the App Store / Google Play.
  bool get _storeMode {
    final plan = widget.plan;
    if (plan?.storeProductId == null) return false;
    try {
      // listen: false so it can be asked during build.
      return Provider.of<StoreController>(context, listen: false).live;
    } on ProviderNotFoundException {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    final id = widget.plan?.storeProductId;
    if (id != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _storeMode) context.read<StoreController>().loadProducts([id]);
      });
    }
  }

  Future<void> _buyInStore() async {
    final plan = widget.plan!;
    final store = context.read<StoreController>();
    setState(() => _paying = true);
    final outcome = await store.buy(plan.storeProductId!);
    if (!mounted) return;
    setState(() => _paying = false);
    switch (outcome) {
      case StoreOutcome.subscribed:
        context.read<UserController>().load();
        context.read<AuctionController>().loadPlan();
        Navigator.pushNamed(context, AppRoutes.subscribed);
      case StoreOutcome.pending:
        showAppMessage(context, 'Your purchase is waiting for approval. Your plan updates as soon as it goes through.');
      case StoreOutcome.cancelled:
        break;
      case StoreOutcome.failed:
        showAppMessage(context, store.error ?? 'The purchase didn’t go through.');
    }
  }

  Future<void> _pay() async {
    if (_storeMode) return _buyInStore();
    final plan = widget.plan;
    final client = context.read<UserController>().client;
    if (plan == null || client == null) {
      Navigator.pushNamed(context, AppRoutes.subscribed);
      return;
    }
    setState(() => _paying = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await client.post('/api/subscriptions', body: {'planId': plan.id});
      if (!mounted) return;
      // New limits apply straight away: refresh the plan, bid counter and profile.
      context.read<UserController>().load();
      context.read<AuctionController>().loadPlan();
      Navigator.pushNamed(context, AppRoutes.subscribed);
    } on ApiException catch (e) {
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.surfaceAlt,
          content: Text(e.message, style: AppText.body.copyWith(fontSize: 12.8.sp)),
        ),
      );
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_storeMode) return _storeBuild(context);
    final plan = widget.plan;
    final price = plan?.price ?? '\$4.99';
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
                  Text(
                    'PAY WITH',
                    style: AppText.captionBold.copyWith(fontSize: 11.2.sp, letterSpacing: 0.9),
                  ),
                  SizedBox(height: 14.h),
                  if (plan == null) ...[
                    PaymentMethodTile(
                      brand: 'VISA',
                      last4: '4827',
                      selected: _selected == 0,
                      onTap: () => setState(() => _selected = 0),
                    ),
                    SizedBox(height: 14.h),
                    PaymentMethodTile(
                      brand: 'MC',
                      last4: '1195',
                      selected: _selected == 1,
                      onTap: () => setState(() => _selected = 1),
                    ),
                    SizedBox(height: 14.h),
                    const AddPaymentMethodTile(),
                  ] else
                    // Store builds will charge through Apple / Google (RevenueCat); until then nothing is charged.
                    Text(
                      'Test mode: no money is charged yet. In the store release this goes through the App Store or Google Play.',
                      style: AppText.bodyDim.copyWith(fontSize: 12.8.sp, height: 1.5),
                    ),
                  SizedBox(height: 22.h),
                  SummaryCard(
                    rows: [MapEntry('${plan?.name ?? 'Silver'} Subscription', plan == null ? '\$4.99/Month' : '$price${plan.period}')],
                    total: price,
                    totalColor: AppColors.planBlue,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24.w, 0, 24.w, 30.h),
            child: PrimaryButton(
              label: _paying ? 'Subscribing…' : 'Pay Now · $price',
              height: 54.h,
              radius: 16.r,
              onTap: _paying ? null : _pay,
            ),
          ),
        ],
      ),
    );
  }

  /// App Store / Google Play checkout, with the disclosures both stores require on a subscription screen.
  Widget _storeBuild(BuildContext context) {
    final plan = widget.plan!;
    final store = context.watch<StoreController>();
    final product = store.product(plan.storeProductId);
    final price = product?.price ?? plan.price;
    final storeName = Platform.isIOS ? 'App Store' : 'Google Play';
    final account = Platform.isIOS ? 'Apple ID' : 'Google Play account';
    final manage = Platform.isIOS ? 'Settings → your name → Subscriptions' : 'Google Play → Payments & subscriptions';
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
                      Text('Subscribe', style: AppText.h1.copyWith(fontSize: 20.5.sp)),
                    ],
                  ),
                  SizedBox(height: 24.h),
                  const BluePlanProgress(step: 1),
                  SizedBox(height: 26.h),
                  SummaryCard(
                    rows: [
                      MapEntry('${plan.name} · ${plan.items}', '$price / year'),
                      const MapEntry('Length', '1 year, renews automatically'),
                    ],
                    total: price,
                    totalColor: AppColors.planBlue,
                  ),
                  SizedBox(height: 18.h),
                  // Wording both stores expect next to an auto-renewing subscription.
                  Text(
                    'Payment is charged to your $account when you confirm. The subscription renews automatically every year '
                    'at $price unless you turn off auto-renew at least 24 hours before the end of the current period. '
                    'Manage or cancel it any time in $manage.',
                    style: AppText.bodyDim.copyWith(fontSize: 12.sp, height: 1.5),
                  ),
                  SizedBox(height: 14.h),
                  Wrap(
                    spacing: 18.w,
                    children: [
                      GestureDetector(
                        onTap: () => LegalLinks.open(context, LegalLinks.terms),
                        child: Text('Terms of Use', style: AppText.link.copyWith(fontSize: 12.8.sp)),
                      ),
                      GestureDetector(
                        onTap: () => LegalLinks.open(context, LegalLinks.privacyPolicy),
                        child: Text('Privacy Policy', style: AppText.link.copyWith(fontSize: 12.8.sp)),
                      ),
                    ],
                  ),
                  if (!store.available) ...[
                    SizedBox(height: 18.h),
                    Text(
                      'The $storeName isn’t reachable right now. Check that you’re signed in to the $storeName and try again.',
                      style: AppText.bodyDim.copyWith(fontSize: 12.8.sp, color: AppColors.red),
                    ),
                  ],
                  SizedBox(height: 24.h),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24.w, 0, 24.w, 30.h),
            child: PrimaryButton(
              key: const Key('store-subscribe'),
              label: _paying ? 'Waiting for $storeName…' : 'Subscribe · $price / year',
              height: 54.h,
              radius: 16.r,
              onTap: _paying ? null : _pay,
            ),
          ),
        ],
      ),
    );
  }
}
