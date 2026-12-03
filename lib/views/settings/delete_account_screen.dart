import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/push_controller.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/layout.dart';
import '../../widgets/api_feedback.dart';
import '../../widgets/app_background.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/buttons.dart';
import '../../widgets/settings_widgets.dart';

/// Settings -> Delete Account, as described on dandcollection.com/delete-account:
/// enter the password, type DELETE, Confirm Deletion. Signing back in within 14 days keeps the account.
/// Required by App Store Guideline 5.1.1(v) and Google Play's account deletion policy.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final auth = context.read<AuthController>();
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final ok = await auth.deleteAccount(password: _password.text, confirm: _confirm.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      if (auth.error != null) showAppMessage(context, auth.error!);
      return;
    }
    // The server already dropped this phone's push token; reset local push state too.
    try {
      await context.read<PushController>().stop();
    } on ProviderNotFoundException {
      // No push in this build.
    }
    if (!mounted) return;
    final store = auth.storeSubscriptionAfterDelete;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt,
        title: Text('Account deletion requested', style: AppText.h3),
        content: Text(
          'You’ve been signed out everywhere. Your account and everything in it will be permanently removed in 14 days. '
          'Changed your mind? Just sign back in before then.'
          '${store == null ? '' : '\n\nYour ${store == 'apple' ? 'App Store' : 'Google Play'} subscription is still active and will keep renewing. '
                  'Cancel it in ${store == 'apple' ? 'Settings → your name → Subscriptions' : 'Google Play → Payments & subscriptions'}.'}',
          style: AppText.bodyDim.copyWith(fontSize: 13.sp, height: 1.5),
        ),
        actions: [
          TextButton(
            key: const Key('delete-account-done'),
            onPressed: () => Navigator.pop(context),
            child: Text('OK', style: AppText.body.copyWith(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.login, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final bullet = AppText.bodyDim.copyWith(fontSize: 13.2.sp, height: 1.5);
    return AppScaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: AppLayout.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: AppLayout.top(62)),
            SettingsHeader(title: 'Delete Account'),
            SizedBox(height: 18.h),
            Text('What happens next', style: AppText.h3.copyWith(fontSize: 15.sp)),
            SizedBox(height: 10.h),
            Text('• You’re signed out everywhere.', style: bullet),
            Text('• Changed your mind? Sign back in within 14 days to keep your account.', style: bullet),
            Text(
              '• After 14 days, your account and everything in it (chips, collections, listings, wishlist and messages) '
              'is permanently removed.',
              style: bullet,
            ),
            SizedBox(height: 12.h),
            Text(
              'If you subscribed through the App Store or Google Play, deleting your account doesn’t cancel it. '
              'Cancel it in your store account settings so you aren’t charged again.',
              style: bullet.copyWith(color: AppColors.amber),
            ),
            SizedBox(height: 24.h),
            AppTextField(
              key: const Key('delete-account-password'),
              label: 'Password',
              controller: _password,
              obscure: true,
              height: 53.h,
            ),
            SizedBox(height: 18.h),
            AppTextField(
              key: const Key('delete-account-confirm'),
              label: 'Type “DELETE” to confirm',
              controller: _confirm,
              height: 53.h,
            ),
            SizedBox(height: 28.h),
            PrimaryButton(
              key: const Key('delete-account-submit'),
              label: _busy ? 'Deleting…' : 'Confirm Deletion',
              height: 54.h,
              radius: 15.r,
              onTap: _busy ? null : _delete,
            ),
            SizedBox(height: 40.h),
          ],
        ),
      ),
    );
  }
}
