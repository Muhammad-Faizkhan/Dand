import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../../controllers/app_controller.dart';
import '../../controllers/user_controller.dart';
import '../../core/api/api_client.dart';
import '../../core/api/orders_api.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/layout.dart';
import '../../core/utils/responsive.dart';
import '../../widgets/app_background.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/buttons.dart';
import '../../widgets/payment_widgets.dart';

/// Buy Now, step 1: where the seller should post the chip.
class ShippingScreen extends StatefulWidget {
  const ShippingScreen({super.key});

  @override
  State<ShippingScreen> createState() => _ShippingScreenState();
}

class _ShippingScreenState extends State<ShippingScreen> {
  OrdersApi? get _api {
    final client = context.read<UserController>().client;
    return client == null ? null : OrdersApi(client);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final api = _api;
      if (api != null) context.read<CheckoutController>().loadAddresses(api);
    });
  }

  Future<void> _addAddress() async {
    final api = _api;
    if (api == null) return;
    final address = await AddAddressSheet.show(context, api);
    if (address != null && mounted) context.read<CheckoutController>().addressAdded(address);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CheckoutController>(
      builder: (context, checkout, _) {
        return AppScaffold(
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: AppLayout.gutter),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: AppLayout.top(61)),
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Icon(Icons.arrow_back, size: 20.8.sp, color: AppColors.white),
                          ),
                          SizedBox(width: 16.w),
                          Text('Shipping', style: AppText.h1.copyWith(fontSize: 20.5.sp)),
                        ],
                      ),
                      SizedBox(height: 24.h),
                      const BluePlanProgress(step: 0),
                      SizedBox(height: 26.h),
                      Text(
                        'DELIVER TO',
                        style: AppText.captionBold.copyWith(
                          fontSize: 11.2.sp,
                          letterSpacing: 0.9,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      SizedBox(height: 14.h),
                      if (checkout.loadingAddresses)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 24.h),
                          child: const Center(child: CircularProgressIndicator(color: AppColors.planBlue)),
                        )
                      else if (checkout.addressError != null)
                        Text(checkout.addressError!, style: AppText.bodyDim.copyWith(fontSize: 12.8.sp))
                      else
                        for (final a in checkout.addresses) ...[
                          _AddressTile(
                            address: a,
                            selected: a.id == checkout.selectedAddressId,
                            onTap: () => checkout.selectAddress(a.id),
                          ),
                          SizedBox(height: 14.h),
                        ],
                      GestureDetector(
                        onTap: _addAddress,
                        child: Container(
                          height: 66.h,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(15.r),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            '+ Add new address',
                            style: AppText.h5.copyWith(fontSize: 13.6.sp, color: const Color(0xFF7E97F0)),
                          ),
                        ),
                      ),
                      SizedBox(height: 26.h),
                      Text(
                        'DELIVERY',
                        style: AppText.captionBold.copyWith(
                          fontSize: 11.2.sp,
                          letterSpacing: 0.9,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      SizedBox(height: 10.h),
                      Text(
                        'The seller posts the chip to this address and adds a tracking number. '
                        'Your payment is held by DAN D until you confirm it arrived.',
                        style: AppText.bodyDim.copyWith(fontSize: 12.8.sp, height: 1.45),
                      ),
                      SizedBox(height: 24.h),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(24.w, 0, 24.w, 30.h),
                child: PrimaryButton(
                  label: 'Continue to Payment',
                  height: 56.h,
                  radius: 15.r,
                  gradient: AppColors.blueGradient,
                  glowColor: AppColors.planBlue,
                  enabled: checkout.selectedAddress != null,
                  onTap: () => Navigator.pushNamed(context, AppRoutes.checkout),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AddressTile extends StatelessWidget {
  const _AddressTile({required this.address, required this.selected, required this.onTap});

  final ShippingAddress address;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(16.w),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(15.r),
          border: Border.all(color: selected ? AppColors.planBlue : AppColors.border, width: selected ? 1.4 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44.w,
              height: 44.w,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.planBlue.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(11.r),
              ),
              child: Icon(Icons.place_outlined, size: 17.6.sp, color: const Color(0xFF7E97F0)),
            ),
            SizedBox(width: 14.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(address.fullName, style: AppText.h4.copyWith(fontSize: 14.4.sp)),
                  SizedBox(height: 6.h),
                  Text(
                    address.singleLine,
                    style: AppText.bodyDim.copyWith(fontSize: 12.8.sp, height: 1.4),
                  ),
                ],
              ),
            ),
            if (selected) Icon(Icons.check_circle, size: 20.sp, color: AppColors.planBlue),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet form that saves a new shipping address.
class AddAddressSheet extends StatefulWidget {
  const AddAddressSheet({super.key, required this.api});

  final OrdersApi api;

  static Future<ShippingAddress?> show(BuildContext context, OrdersApi api) {
    return showModalBottomSheet<ShippingAddress>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.black.withValues(alpha: 0.55),
      constraints: BoxConstraints(maxWidth: AppResponsive.overlayMaxWidth(context)),
      builder: (_) => AddAddressSheet(api: api),
    );
  }

  @override
  State<AddAddressSheet> createState() => _AddAddressSheetState();
}

class _AddAddressSheetState extends State<AddAddressSheet> {
  final _name = TextEditingController();
  final _line1 = TextEditingController();
  final _line2 = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _zip = TextEditingController();
  final _phone = TextEditingController();
  String _country = 'US';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _line1, _line2, _city, _state, _zip, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final required = [_name, _line1, _city, _state, _zip];
    if (required.any((c) => c.text.trim().isEmpty)) {
      setState(() => _error = 'Fill in name, street, city, state and ZIP.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final address = await widget.api.addAddress(
        fullName: _name.text.trim(),
        line1: _line1.text.trim(),
        line2: _line2.text.trim(),
        city: _city.text.trim(),
        state: _state.text.trim(),
        zip: _zip.text.trim(),
        country: _country,
        phone: _phone.text.trim(),
      );
      if (mounted) Navigator.pop(context, address);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        padding: EdgeInsets.fromLTRB(22.w, 18.h, 22.w, 30.h + navigationBarInset(context)),
        decoration: BoxDecoration(
          color: AppColors.sheet,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26.r)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('New address', style: AppText.h2.copyWith(fontSize: 17.6.sp)),
              SizedBox(height: 18.h),
              AppTextField(label: 'Full name', controller: _name, height: 53.h),
              SizedBox(height: 12.h),
              AppTextField(label: 'Street address', controller: _line1, height: 53.h),
              SizedBox(height: 12.h),
              AppTextField(label: 'Apt, suite (optional)', controller: _line2, height: 53.h),
              SizedBox(height: 12.h),
              AppTextField(label: 'City', controller: _city, height: 53.h),
              SizedBox(height: 12.h),
              Row(
                children: [
                  Expanded(child: AppTextField(label: 'State / Province', controller: _state, height: 53.h)),
                  SizedBox(width: 12.w),
                  Expanded(child: AppTextField(label: 'ZIP / Postal code', controller: _zip, height: 53.h)),
                ],
              ),
              SizedBox(height: 12.h),
              AppTextField(
                label: 'Phone (optional)',
                controller: _phone,
                height: 53.h,
                keyboardType: TextInputType.phone,
              ),
              SizedBox(height: 14.h),
              Row(
                children: [
                  for (final c in const ['US', 'CA']) ...[
                    ChoiceChip(
                      label: Text(c == 'US' ? 'United States' : 'Canada'),
                      selected: _country == c,
                      onSelected: (_) => setState(() => _country = c),
                    ),
                    SizedBox(width: 10.w),
                  ],
                ],
              ),
              if (_error != null) ...[
                SizedBox(height: 12.h),
                Text(_error!, style: AppText.bodyDim.copyWith(fontSize: 12.8.sp, color: AppColors.redSolid)),
              ],
              SizedBox(height: 20.h),
              PrimaryButton(
                label: _saving ? 'Saving…' : 'Save address',
                height: 54.h,
                radius: 15.r,
                gradient: AppColors.blueGradient,
                glowColor: AppColors.planBlue,
                enabled: !_saving,
                onTap: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
