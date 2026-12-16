import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import '../controllers/user_controller.dart';
import '../core/api/api_client.dart';
import '../core/api/safety_api.dart';
import '../core/constants/app_colors.dart';
import '../core/constants/app_text_styles.dart';
import '../core/utils/responsive.dart';
import 'api_feedback.dart';
import 'buttons.dart';
import 'confirm_dialog.dart';
import 'busy_tap.dart';

/// Report and block, from a profile, a chat, a message or a listing.
///
/// Every entry point needs the signed-in API client; offline (design data)
/// there is nobody real to report, so callers only show these when live.
class SafetyActions {
  SafetyActions._();

  static ApiClient? _client(BuildContext context) {
    try {
      return context.read<UserController>().client;
    } on ProviderNotFoundException {
      return null;
    }
  }

  /// "Report …" flow: pick a reason, optionally add a note and block the
  /// person too. Shows a confirmation when it's sent.
  static Future<void> report(
    BuildContext context, {
    required ReportTarget target,
    required int targetId,
    required String what,
    int? userId,
    String? userName,
  }) async {
    final client = _client(context);
    if (client == null) return;
    final result = await showModalBottomSheet<_ReportResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.black.withValues(alpha: 0.55),
      constraints: BoxConstraints(maxWidth: AppResponsive.overlayMaxWidth(context)),
      builder: (_) => _ReportSheet(what: what, canBlock: userId != null, userName: userName),
    );
    if (result == null || !context.mounted) return;
    final api = SafetyApi(client);
    try {
      await runWithLoader(context, () async {
        await api.report(target: target, targetId: targetId, reason: result.reason, details: result.details);
        if (result.block && userId != null) await api.block(userId);
      });
      if (!context.mounted) return;
      showAppMessage(
        context,
        result.block
            ? 'Thanks — we’ll review your report. You won’t see ${userName ?? 'this user'} any more.'
            : 'Thanks — we’ll review your report within 24 hours.',
      );
    } on ApiException catch (e) {
      if (context.mounted) showAppMessage(context, e.message);
    }
  }

  /// Asks, then blocks [userId]. Returns true once they're blocked.
  static Future<bool> block(BuildContext context, {required int userId, required String name}) async {
    final client = _client(context);
    if (client == null) return false;
    final sure = await ConfirmDialog.ask(
      context,
      title: 'Block $name?',
      message:
          'You won’t see each other’s profile, chips or listings, and neither of you can message, trade, make offers or bid with the other. '
          'Pending trades and offers between you are cancelled. They aren’t told. You can unblock them in Settings.',
      confirmLabel: 'Block',
      cancelLabel: 'Cancel',
      destructive: true,
    );
    if (sure != true || !context.mounted) return false;
    try {
      await runWithLoader(context, () => SafetyApi(client).block(userId));
      if (context.mounted) showAppMessage(context, '$name is blocked.');
      return true;
    } on ApiException catch (e) {
      if (context.mounted) showAppMessage(context, e.message);
      return false;
    }
  }

  /// Unblocks [userId] straight away (it's harmless to undo). Returns true on success.
  static Future<bool> unblock(BuildContext context, {required int userId, required String name}) async {
    final client = _client(context);
    if (client == null) return false;
    try {
      await SafetyApi(client).unblock(userId);
      if (context.mounted) showAppMessage(context, '$name is unblocked.');
      return true;
    } on ApiException catch (e) {
      if (context.mounted) showAppMessage(context, e.message);
      return false;
    }
  }

  /// The "⋮" menu for another collector: Report and Block / Unblock.
  /// Returns the new blocked state when it changed, null otherwise.
  static Future<bool?> userMenu(
    BuildContext context, {
    required int userId,
    required String name,
    bool blockedByMe = false,
  }) async {
    final choice = await showModalBottomSheet<_MenuChoice>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.black.withValues(alpha: 0.55),
      constraints: BoxConstraints(maxWidth: AppResponsive.overlayMaxWidth(context)),
      builder: (_) => _SheetFrame(
        title: name,
        children: [
          _SheetOption(
            key: const Key('safety-report-user'),
            icon: Icons.flag_outlined,
            label: 'Report $name',
            onTap: (c) => Navigator.pop(c, _MenuChoice.report),
          ),
          SizedBox(height: 12.h),
          _SheetOption(
            key: const Key('safety-block-user'),
            icon: blockedByMe ? Icons.lock_open_rounded : Icons.block_rounded,
            label: blockedByMe ? 'Unblock $name' : 'Block $name',
            tint: blockedByMe ? null : AppColors.redSolid,
            onTap: (c) => Navigator.pop(c, _MenuChoice.toggleBlock),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return null;
    switch (choice) {
      case _MenuChoice.report:
        await report(context, target: ReportTarget.user, targetId: userId, what: name, userId: blockedByMe ? null : userId, userName: name);
        return null;
      case _MenuChoice.toggleBlock:
        if (blockedByMe) return await unblock(context, userId: userId, name: name) ? false : null;
        return await block(context, userId: userId, name: name) ? true : null;
    }
  }
}

enum _MenuChoice { report, toggleBlock }

class _ReportResult {
  const _ReportResult(this.reason, this.details, this.block);

  final ReportReason reason;
  final String? details;
  final bool block;
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.what, required this.canBlock, this.userName});

  final String what;
  final bool canBlock;
  final String? userName;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  ReportReason? _reason;
  bool _block = false;
  final _details = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Keeps the note field above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _SheetFrame(
        title: 'Report ${widget.what}',
        subtitle: 'Why are you reporting this? Our team reviews every report.',
        scrollable: true,
        children: [
          for (final r in ReportReason.values) ...[
            _ReasonRow(reason: r, selected: _reason == r, onTap: () => setState(() => _reason = r)),
            SizedBox(height: 10.h),
          ],
          SizedBox(height: 4.h),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 14.w),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(15.r),
              border: Border.all(color: AppColors.border),
            ),
            child: TextField(
              key: const Key('report-details'),
              controller: _details,
              maxLines: 3,
              minLines: 2,
              maxLength: 2000,
              style: AppText.field,
              cursorColor: AppColors.red,
              decoration: InputDecoration(
                border: InputBorder.none,
                counterText: '',
                hintText: 'Add details (optional)',
                hintStyle: AppText.field.copyWith(color: AppColors.textSecondary),
              ),
            ),
          ),
          if (widget.canBlock) ...[
            SizedBox(height: 12.h),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _block = !_block),
              child: Row(
                children: [
                  Checkbox(
                    key: const Key('report-also-block'),
                    value: _block,
                    activeColor: AppColors.redSolid,
                    side: const BorderSide(color: AppColors.textSecondary),
                    onChanged: (v) => setState(() => _block = v ?? false),
                  ),
                  Expanded(
                    child: Text(
                      'Also block ${widget.userName ?? 'this user'}',
                      style: AppText.body.copyWith(fontSize: 13.6.sp),
                    ),
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: 16.h),
          PrimaryButton(
            key: const Key('report-submit'),
            label: 'Send report',
            height: 54.h,
            radius: 15.r,
            onTap: () {
              final reason = _reason;
              if (reason == null) {
                showAppMessage(context, 'Choose a reason first.');
                return;
              }
              Navigator.pop(context, _ReportResult(reason, _details.text, _block));
            },
          ),
        ],
      ),
    );
  }
}

class _ReasonRow extends StatelessWidget {
  const _ReasonRow({required this.reason, required this.selected, required this.onTap});

  final ReportReason reason;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('report-reason-${reason.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: selected ? AppColors.redTint : AppColors.surface,
          borderRadius: BorderRadius.circular(15.r),
          border: Border.all(color: selected ? AppColors.redBorder : AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(reason.label, style: AppText.h4.copyWith(fontSize: 14.sp)),
                  SizedBox(height: 3.h),
                  Text(reason.hint, style: AppText.bodyDim.copyWith(fontSize: 12.sp)),
                ],
              ),
            ),
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              size: 19.2.sp,
              color: selected ? AppColors.redSolid : AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// The app's bottom-sheet chrome: handle, title and content.
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.children, this.subtitle, this.scrollable = false});

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 42.w,
            height: 5.h,
            decoration: BoxDecoration(color: const Color(0xFF4A4A4E), borderRadius: BorderRadius.circular(3.r)),
          ),
        ),
        SizedBox(height: 22.h),
        Text(title, style: AppText.h2.copyWith(fontSize: 17.6.sp)),
        if (subtitle != null) ...[
          SizedBox(height: 6.h),
          Text(subtitle!, style: AppText.bodyDim.copyWith(fontSize: 12.8.sp, height: 1.4)),
        ],
        SizedBox(height: 18.h),
        ...children,
      ],
    );
    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
        padding: EdgeInsets.fromLTRB(22.w, 12.h, 22.w, 24.h),
        decoration: BoxDecoration(
          color: AppColors.sheet,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26.r)),
        ),
        child: scrollable ? SingleChildScrollView(child: content) : content,
      ),
    );
  }
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({super.key, required this.icon, required this.label, required this.onTap, this.tint});

  final IconData icon;
  final String label;
  final void Function(BuildContext context) onTap;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final color = tint ?? AppColors.white;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(context),
      child: Container(
        height: 60.h,
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(15.r),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 19.2.sp, color: color),
            SizedBox(width: 16.w),
            Expanded(
              child: Text(label, overflow: TextOverflow.ellipsis, style: AppText.h4.copyWith(fontSize: 14.4.sp, color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
