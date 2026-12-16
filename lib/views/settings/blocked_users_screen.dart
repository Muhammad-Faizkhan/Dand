import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../../controllers/app_controller.dart';
import '../../controllers/user_controller.dart';
import '../../core/api/api_client.dart';
import '../../core/api/safety_api.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/utils/format.dart';
import '../../core/utils/layout.dart';
import '../../widgets/app_background.dart';
import '../../widgets/common.dart';
import '../../widgets/safety_actions.dart';
import '../../widgets/settings_widgets.dart';
import '../../widgets/busy_tap.dart';

/// Settings -> Blocked Users: everyone this account has blocked, with Unblock.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  List<BlockedUser>? _users;
  String? _error;

  ApiClient? get _client {
    try {
      return context.read<UserController>().client;
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final client = _client;
    if (client == null) {
      setState(() => _users = const []);
      return;
    }
    try {
      final users = await SafetyApi(client).blocked();
      if (!mounted) return;
      setState(() {
        _users = users;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _unblock(BlockedUser user) async {
    if (!await SafetyActions.unblock(context, userId: user.id, name: user.name) || !mounted) return;
    setState(() => _users = [for (final u in _users ?? const <BlockedUser>[]) if (u.id != user.id) u]);
    // Their conversations come back to the inbox.
    try {
      context.read<ChatController>().loadConversations();
    } on ProviderNotFoundException {
      // No chat in this build.
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return AppScaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: AppLayout.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: AppLayout.top(62)),
            SettingsHeader(title: 'Blocked Users'),
            SizedBox(height: 10.h),
            Text(
              'Blocked collectors can’t see your profile or listings, message you, trade with you or bid on your auctions — and you won’t see theirs.',
              style: AppText.bodyDim.copyWith(fontSize: 12.8.sp, height: 1.45),
            ),
            SizedBox(height: 22.h),
            if (_error != null)
              Text(_error!, style: AppText.bodyDim.copyWith(fontSize: 13.6.sp))
            else if (users == null)
              Text('Loading…', style: AppText.bodyDim.copyWith(fontSize: 13.6.sp))
            else if (users.isEmpty)
              Text('You haven’t blocked anyone.', style: AppText.bodyDim.copyWith(fontSize: 13.6.sp))
            else
              for (final u in users) ...[
                Container(
                  height: 68.h,
                  padding: EdgeInsets.symmetric(horizontal: 14.w),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(15.r),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      InitialsAvatar(initials: initialsOf(u.name), size: 42.w, fontSize: 14),
                      SizedBox(width: 14.w),
                      Expanded(
                        child: Text(u.name, overflow: TextOverflow.ellipsis, style: AppText.body.copyWith(fontSize: 14.4.sp)),
                      ),
                      LoadingTap(
                        key: Key('unblock-${u.id}'),
                        onTap: () => _unblock(u),
                        child: Text('Unblock', style: AppText.link.copyWith(fontSize: 13.6.sp)),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 12.h),
              ],
            SizedBox(height: 40.h),
          ],
        ),
      ),
    );
  }
}
