import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../controllers/app_controller.dart';
import '../../controllers/user_controller.dart';
import '../../core/api/api_client.dart';
import '../../core/api/orders_api.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/app_data.dart';
import '../../core/utils/format.dart';
import '../../core/utils/layout.dart';
import '../../widgets/app_background.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/buttons.dart';
import '../../widgets/busy_tap.dart';

/// Track Order for a real purchase. Buyer and seller see the same timeline;
/// each gets the buttons for their next step.
class TrackOrderScreen extends StatefulWidget {
  const TrackOrderScreen({super.key, this.orderId});

  final int? orderId;

  @override
  State<TrackOrderScreen> createState() => _TrackOrderScreenState();
}

class _TrackOrderScreenState extends State<TrackOrderScreen> {
  ApiOrder? _order;
  String? _error;
  bool _busy = false;
  SalesBalance? _payouts;

  OrdersApi? get _api {
    final client = context.read<UserController>().client;
    return client == null ? null : OrdersApi(client);
  }

  int? get _me => context.read<UserController>().userId;

  @override
  void initState() {
    super.initState();
    if (widget.orderId != null) WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) return;
    try {
      final order = await api.order(widget.orderId!);
      SalesBalance? payouts;
      if (order.sellerId == _me) payouts = await api.salesBalance().catchError((_) => SalesBalance.empty);
      if (mounted) {
        setState(() {
          _order = order;
          _payouts = payouts;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceAlt,
        content: Text(text, style: AppText.body.copyWith(fontSize: 12.8.sp)),
      ),
    );
  }

  Future<void> _advance(String status, {String? tracking}) async {
    final api = _api;
    if (api == null) return;
    setState(() => _busy = true);
    try {
      final order = await api.advance(widget.orderId!, status, trackingNumber: tracking);
      if (mounted) setState(() => _order = order);
    } on ApiException catch (e) {
      _say(e.message);
      // The change may have gone through before the connection dropped.
      if (mounted) await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markShipped() async {
    final ctrl = TextEditingController();
    final tracking = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.sheet,
        title: Text('Mark as shipped', style: AppText.h3.copyWith(fontSize: 16.sp)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add the tracking number so the buyer can follow the parcel.',
              style: AppText.bodyDim.copyWith(fontSize: 12.8.sp),
            ),
            SizedBox(height: 14.h),
            AppTextField(label: 'Tracking number', controller: ctrl, height: 53.h),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Shipped')),
        ],
      ),
    );
    ctrl.dispose();
    if (tracking == null) return;
    if (tracking.isEmpty) {
      _say('Add a tracking number first.');
      return;
    }
    await _advance('SHIPPED', tracking: tracking);
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.sheet,
        title: Text(title, style: AppText.h3.copyWith(fontSize: 16.sp)),
        content: Text(body, style: AppText.bodyDim.copyWith(fontSize: 13.2.sp, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _received() async {
    final ok = await _confirm(
      'Chip arrived?',
      'Confirm only once you have the chip in hand. DAN D then pays the seller, and this can\'t be undone.',
      'Yes, I have it',
    );
    if (ok) await _advance('DELIVERED');
  }

  Future<void> _cancel() async {
    final ok = await _confirm(
      'Cancel this order?',
      'The buyer gets a full refund and the sale is cancelled.',
      'Cancel & refund',
    );
    if (ok) await _advance('CANCELLED');
  }

  Future<void> _setUpPayouts() async {
    final api = _api;
    if (api == null) return;
    try {
      final url = await api.payoutSetupUrl();
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on ApiException catch (e) {
      _say(e.message);
    }
  }

  void _message(ApiOrder o) {
    final selling = o.sellerId == _me;
    final otherId = selling ? o.buyerId : o.sellerId;
    final name = selling ? o.buyerName : o.sellerName;
    Navigator.pushNamed(context, AppRoutes.chat, arguments: context.read<ChatController>().threadWith(otherId, name, null));
  }

  String _date(DateTime? d) => d == null ? '' : shortDate(d);

  @override
  Widget build(BuildContext context) {
    if (widget.orderId == null || _api == null) return const _DemoTrackOrder();
    final o = _order;
    return AppScaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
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
                  Text('Track Order', style: AppText.h1.copyWith(fontSize: 20.5.sp)),
                ],
              ),
              SizedBox(height: 26.h),
              if (o == null)
                Padding(
                  padding: EdgeInsets.only(top: 40.h),
                  child: Center(
                    child: _error == null
                        ? const CircularProgressIndicator(color: AppColors.planBlue)
                        : Text(_error!, style: AppText.bodyDim.copyWith(fontSize: 13.2.sp)),
                  ),
                )
              else
                ..._details(o),
              SizedBox(height: 40.h),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _details(ApiOrder o) {
    final selling = o.sellerId == _me;
    final steps = <(String, String, int)>[];
    int state(bool done, bool current) => done ? 0 : (current ? 1 : 2);
    if (o.status == OrderStatus.cancelled) {
      steps.add(('Order cancelled', o.payoutStatus == 'REFUNDED' ? 'Payment refunded to the buyer' : '', 0));
    } else {
      final paid = o.status != OrderStatus.pending;
      final shipped = o.shippedAt != null;
      final delivered = o.deliveredAt != null;
      final released = o.payoutStatus == 'RELEASED';
      steps
        ..add(('Paid', paid ? _date(o.createdAt) : 'Waiting for the card payment', state(paid, !paid)))
        ..add((
          'Shipped',
          shipped ? 'Tracking: ${o.trackingNumber ?? '-'}' : (selling ? 'Post it and add the tracking number' : 'Waiting for the seller'),
          state(shipped, paid && !shipped),
        ))
        ..add((
          'Received',
          delivered ? _date(o.deliveredAt) : (selling ? 'Waiting for the buyer to confirm' : 'Tap "I received it" when it arrives'),
          state(delivered, shipped && !delivered),
        ))
        ..add((
          selling ? 'Paid to you' : 'Seller paid',
          released ? 'Sent to the seller\'s payout account' : 'DAN D releases the money after delivery',
          state(released, delivered && !released),
        ));
    }

    final payouts = _payouts;
    return [
      Container(
        height: 86.h,
        padding: EdgeInsets.symmetric(horizontal: 14.w),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 58.w,
              height: 58.w,
              decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(6.r)),
              clipBehavior: Clip.antiAlias,
              child: o.imageUrl == null
                  ? Icon(Icons.casino_outlined, color: AppColors.black, size: 24.sp)
                  : Image.network(
                      o.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(Icons.casino_outlined, color: AppColors.black, size: 24.sp),
                    ),
            ),
            SizedBox(width: 16.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(o.itemName, style: AppText.h3.copyWith(fontSize: 16.sp), maxLines: 1, overflow: TextOverflow.ellipsis),
                  SizedBox(height: 5.h),
                  Text(
                    '${o.number} · ${o.total} · ${selling ? 'sold to ${o.buyerName}' : 'from ${o.sellerName}'}',
                    style: AppText.bodyDim.copyWith(fontSize: 12.8.sp),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (selling && o.address != null && o.status == OrderStatus.paid) ...[
        SizedBox(height: 16.h),
        _InfoCard(
          icon: Icons.local_shipping_outlined,
          title: 'Ship to',
          body: '${o.address!.fullName}\n${o.address!.singleLine}${o.address!.phone == null ? '' : '\n${o.address!.phone}'}',
        ),
      ],
      if (selling && payouts != null && !payouts.payoutsEnabled && o.status != OrderStatus.cancelled) ...[
        SizedBox(height: 16.h),
        _InfoCard(
          icon: Icons.account_balance_outlined,
          title: 'Set up payouts to get paid',
          body: 'Add your bank details with Stripe once. DAN D sends your money there after the buyer confirms delivery.',
          action: 'Set up payouts',
          onAction: _setUpPayouts,
        ),
      ],
      SizedBox(height: 28.h),
      for (var i = 0; i < steps.length; i++)
        _TimelineRow(title: steps[i].$1, sub: steps[i].$2, state: steps[i].$3, last: i == steps.length - 1),
      SizedBox(height: 14.h),
      if (selling && o.status == OrderStatus.paid) ...[
        PrimaryButton(
          label: 'Mark as shipped',
          height: 56.h,
          radius: 15.r,
          gradient: AppColors.blueGradient,
          glowColor: AppColors.planBlue,
          enabled: !_busy,
          onTap: _markShipped,
        ),
        SizedBox(height: 12.h),
        SecondaryButton(label: 'Cancel & refund buyer', height: 52.h, radius: 15.r, onTap: _busy ? null : _cancel),
        SizedBox(height: 12.h),
      ],
      if (!selling && o.status == OrderStatus.shipped) ...[
        PrimaryButton(
          label: 'I received it',
          height: 56.h,
          radius: 15.r,
          gradient: AppColors.blueGradient,
          glowColor: AppColors.planBlue,
          enabled: !_busy,
          onTap: _received,
        ),
        SizedBox(height: 12.h),
      ],
      SecondaryButton(
        label: selling ? 'Message Buyer' : 'Message Seller',
        height: 56.h,
        radius: 15.r,
        onTap: () => _message(o),
      ),
    ];
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.title, required this.body, this.action, this.onAction});

  final IconData icon;
  final String title;
  final String body;
  final String? action;
  final TapAction? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(15.r),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20.sp, color: const Color(0xFF7E97F0)),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.h4.copyWith(fontSize: 14.4.sp)),
                SizedBox(height: 6.h),
                Text(body, style: AppText.bodyDim.copyWith(fontSize: 12.8.sp, height: 1.45)),
                if (action != null) ...[
                  SizedBox(height: 10.h),
                  LoadingTap(
                    onTap: onAction,
                    child: Text(action!, style: AppText.link.copyWith(fontSize: 13.2.sp, color: const Color(0xFF7E97F0))),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The design's static Track Order, shown in demo mode (no signed-in API session).
class _DemoTrackOrder extends StatelessWidget {
  const _DemoTrackOrder();

  static const _steps = <(String, String, int)>[
    ('Order confirmed', 'Jul 16, 10:24 AM', 0),
    ('Packed by seller', 'Jul 17, 3:10 PM', 0),
    ('In transit', 'Currently on the way', 1),
    ('Delivered', 'Est. Jul 21–23', 2),
  ];

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: SingleChildScrollView(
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
                Text('Track Order', style: AppText.h1.copyWith(fontSize: 20.5.sp)),
              ],
            ),
            SizedBox(height: 26.h),
            Container(
              height: 86.h,
              padding: EdgeInsets.symmetric(horizontal: 14.w),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 58.w,
                    height: 58.w,
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(6.r),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(AppData.yankeeBristol.image, fit: BoxFit.cover),
                  ),
                  SizedBox(width: 16.w),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Yankee Bristol', style: AppText.h3.copyWith(fontSize: 16.sp)),
                      SizedBox(height: 5.h),
                      Text(
                        'Order #DD-9142 · \$53.00',
                        style: AppText.bodyDim.copyWith(fontSize: 12.8.sp),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: 28.h),
            for (var i = 0; i < _steps.length; i++)
              _TimelineRow(title: _steps[i].$1, sub: _steps[i].$2, state: _steps[i].$3, last: i == 3),
            SizedBox(height: 14.h),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 25.w),
              child: SecondaryButton(
                label: 'Message Seller',
                height: 56.h,
                radius: 15.r,
                onTap: () => Navigator.pushNamed(context, AppRoutes.chat, arguments: 'Tom'),
              ),
            ),
            SizedBox(height: 40.h),
          ],
        ),
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.title, required this.sub, required this.state, required this.last});

  final String title;
  final String sub;

  /// 0 done, 1 current, 2 still to come.
  final int state;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final done = state == 0;
    final current = state == 1;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 30.w,
                height: 30.w,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? AppColors.planBlue : Colors.transparent,
                  border: Border.all(
                    color: done || current ? AppColors.planBlue : const Color(0xFF3A3A3E),
                    width: 2,
                  ),
                ),
                child: done
                    ? Icon(Icons.check, size: 12.8.sp, color: AppColors.white)
                    : current
                    ? Container(
                        width: 11.w,
                        height: 11.w,
                        decoration: const BoxDecoration(
                          color: AppColors.planBlue,
                          shape: BoxShape.circle,
                        ),
                      )
                    : null,
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2.w,
                    color: done ? AppColors.planBlue : const Color(0xFF3A3A3E),
                  ),
                ),
            ],
          ),
          SizedBox(width: 16.w),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 22.h : 30.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.h4.copyWith(
                      fontSize: 15.2.sp,
                      color: state == 2 ? AppColors.textSecondary : AppColors.white,
                    ),
                  ),
                  SizedBox(height: 5.h),
                  Text(
                    sub,
                    style: AppText.bodyDim.copyWith(
                      fontSize: 12.8.sp,
                      color: current ? const Color(0xFF5470F0) : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
