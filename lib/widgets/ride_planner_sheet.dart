import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';

import '../controllers/dealers_controller.dart';
import '../core/api/api_client.dart';
import '../core/constants/app_colors.dart';
import '../core/constants/app_text_styles.dart';
import '../core/utils/responsive.dart';

/// Start, end, and how far off the way to look (client, Dec 2026: "start your
/// location and your ending location and dealers along the way can be seen").
class RidePlannerSheet extends StatefulWidget {
  const RidePlannerSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.sheet,
    constraints: BoxConstraints(maxWidth: AppResponsive.overlayMaxWidth(context)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24.r))),
    builder: (_) => const RidePlannerSheet(),
  );

  @override
  State<RidePlannerSheet> createState() => _RidePlannerSheetState();
}

class _RidePlannerSheetState extends State<RidePlannerSheet> {
  Place? _start, _end;
  int _miles = 25;
  bool _busy = false;
  String? _error;

  Future<void> _show() async {
    final ctrl = context.read<DealersController>();
    final here = ctrl.located ? ctrl.center : null;
    final start = _start?.at ?? here, end = _end?.at;
    if (start == null) return setState(() => _error = 'Choose where the ride starts.');
    if (end == null) return setState(() => _error = 'Choose where the ride ends.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ctrl.planRide(start, end, miles: _miles);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final located = context.read<DealersController>().located;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(22.w, 22.h, 22.w, 18.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Plan a ride', style: AppText.h1.copyWith(fontSize: 20.sp)),
              SizedBox(height: 16.h),
              _PlaceField(
                key: const Key('ride-start'),
                label: 'Start',
                hint: located ? 'My location (or type a town)' : 'Town or address',
                onPicked: (p) => _start = p,
              ),
              SizedBox(height: 14.h),
              _PlaceField(key: const Key('ride-end'), label: 'End', hint: 'Town or address', onPicked: (p) => _end = p),
              SizedBox(height: 16.h),
              Text('Dealers within', style: AppText.bodyDim.copyWith(fontSize: 12.8.sp)),
              SizedBox(height: 8.h),
              Wrap(
                spacing: 8.w,
                children: [
                  for (final m in const [10, 25, 50])
                    ChoiceChip(
                      label: Text('$m miles', style: AppText.button.copyWith(fontSize: 12.8.sp)),
                      selected: _miles == m,
                      showCheckmark: false,
                      selectedColor: AppColors.redSolid,
                      backgroundColor: AppColors.surfaceAlt,
                      onSelected: (_) => setState(() => _miles = m),
                    ),
                ],
              ),
              if (_error != null) ...[
                SizedBox(height: 10.h),
                Text(_error!, style: AppText.body.copyWith(fontSize: 12.8.sp, color: AppColors.red)),
              ],
              SizedBox(height: 16.h),
              SizedBox(
                width: double.infinity,
                height: 52.h,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.redSolid,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15.r)),
                  ),
                  onPressed: _busy ? null : _show,
                  child: Text(_busy ? 'Finding dealers…' : 'Show dealers on the way', style: AppText.button.copyWith(fontSize: 14.4.sp)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Text box with town / address suggestions under it.
class _PlaceField extends StatefulWidget {
  const _PlaceField({super.key, required this.label, required this.hint, required this.onPicked});

  final String label;
  final String hint;
  final ValueChanged<Place?> onPicked;

  @override
  State<_PlaceField> createState() => _PlaceFieldState();
}

class _PlaceFieldState extends State<_PlaceField> {
  final _text = TextEditingController();
  Timer? _debounce;
  List<Place> _hits = const [];
  String? _note;

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    widget.onPicked(null);
    setState(() {
      _hits = const [];
      _note = null;
    });
    if (value.trim().length < 3) return;
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      final ctrl = context.read<DealersController>();
      List<Place>? found;
      try {
        found = await ctrl.searchPlaces(value.trim());
      } catch (_) {
        // Shown as a note below.
      }
      if (!mounted || value != _text.text) return;
      setState(() {
        _hits = found ?? const [];
        _note = found == null ? "Couldn't search. Check your connection." : (found.isEmpty ? 'No matches.' : null);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: AppText.bodyDim.copyWith(fontSize: 12.8.sp)),
        SizedBox(height: 6.h),
        TextField(
          controller: _text,
          onChanged: _onChanged,
          style: AppText.body.copyWith(fontSize: 14.sp),
          cursorColor: AppColors.white,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: AppColors.surfaceAlt,
            hintText: widget.hint,
            hintStyle: AppText.bodyDim.copyWith(fontSize: 13.6.sp),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.r), borderSide: BorderSide.none),
          ),
        ),
        if (_note != null) Padding(padding: EdgeInsets.only(top: 6.h), child: Text(_note!, style: AppText.bodyDim)),
        for (final p in _hits)
          InkWell(
            onTap: () {
              _text.text = p.label;
              widget.onPicked(p);
              FocusScope.of(context).unfocus();
              setState(() => _hits = const []);
            },
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10.h, horizontal: 6.w),
              child: Row(
                children: [
                  Icon(Icons.place_outlined, size: 16.sp, color: AppColors.textSecondary),
                  SizedBox(width: 10.w),
                  Expanded(child: Text(p.label, style: AppText.body.copyWith(fontSize: 13.6.sp))),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
