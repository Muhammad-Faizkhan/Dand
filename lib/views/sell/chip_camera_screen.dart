import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../models/item_type.dart';
import '../../widgets/image_source_sheet.dart';

/// What the item camera hands back: the front, and the back when it was taken.
typedef ItemPhotos = ({String front, String? back});

/// Live camera with a circle or rectangle guide, used only when adding an item
/// (Add Item / Add to Marketplace). The item is lined up inside the guide and the
/// saved photo is the box around it, so the item fills the image. For items with
/// two sides it then asks for the back, which can be skipped.
///
/// Every other photo in the app (profile, covers, feedback) keeps the normal
/// system camera via [ImageSourceSheet].
///
/// Pops with the photos to use (cropped camera shots, or a gallery pick), or
/// null if the user closed it. With [backOnly] the one photo taken is `front`.
class ChipCameraScreen extends StatefulWidget {
  const ChipCameraScreen({super.key, this.type = ItemType.chip, this.backOnly = false});

  final ItemType type;

  /// Taking just the back, for an item whose front is already there.
  final bool backOnly;

  static Route<ItemPhotos> route({ItemType type = ItemType.chip, bool backOnly = false}) =>
      MaterialPageRoute<ItemPhotos>(builder: (_) => ChipCameraScreen(type: type, backOnly: backOnly));

  /// US and Canadian plates are 12 x 6 in.
  static const double plateRatio = 2;

  /// The camera opens zoomed in by this much. At 1x a 39 mm chip only fills the
  /// guide with the phone about 8 cm away, closer than most phone lenses can focus
  /// (iPhone main cameras need 15-24 cm), so chips came out blurry. At 2x the
  /// phone is held twice as far away, where auto-focus works.
  static const double startZoom = 2;

  /// Circle diameter in design units, and where its centre sits as a fraction
  /// of the screen height.
  static const double circleDesign = 300;
  static const double circleCenterY = 0.44;

  /// Zoom changes by this much per +/- tap.
  static const double zoomStep = 0.5;

  /// The part of a photo (already upright) that sits under the guide, when the
  /// photo is shown like the preview: centred and covering [view]. Returns the
  /// box around the guide in photo pixels, kept inside the photo.
  static Rect cropRectFor({required Size view, required Rect guide, required Size photo}) {
    final k = math.max(view.width / photo.width, view.height / photo.height);
    final dx = (photo.width * k - view.width) / 2;
    final dy = (photo.height * k - view.height) / 2;
    // Shrinks to fit the photo without changing the guide's proportions.
    final fit = math.min(1.0, math.min(photo.width * k / guide.width, photo.height * k / guide.height));
    final w = guide.width * fit / k;
    final h = guide.height * fit / k;
    final left = ((guide.center.dx + dx) / k - w / 2).clamp(0.0, photo.width - w);
    final top = ((guide.center.dy + dy) / k - h / 2).clamp(0.0, photo.height - h);
    return Rect.fromLTWH(left, top, w, h);
  }

  /// Where a point on screen falls on the camera preview, as the 0..1 position
  /// the camera expects for focus and exposure. The preview is centred and
  /// covers [view], like [cropRectFor] assumes; [preview] is its upright size.
  static Offset previewPointFor({required Size view, required Offset point, required Size preview}) {
    final k = math.max(view.width / preview.width, view.height / preview.height);
    final dx = (preview.width * k - view.width) / 2;
    final dy = (preview.height * k - view.height) / 2;
    return Offset(
      ((point.dx + dx) / (preview.width * k)).clamp(0.0, 1.0),
      ((point.dy + dy) / (preview.height * k)).clamp(0.0, 1.0),
    );
  }

  @override
  State<ChipCameraScreen> createState() => _ChipCameraScreenState();
}

class _ChipCameraScreenState extends State<ChipCameraScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  String? _error;
  bool _busy = false;
  double _zoom = 1, _minZoom = 1, _maxZoom = 1, _pinchStartZoom = 1;

  /// Where the last tap-to-focus landed, shown as a ring for a moment.
  Offset? _focusRing;

  /// The guide centre and screen size from the last layout, so focus can be
  /// pointed at the chip as soon as the camera is ready.
  Offset? _guideCenter;
  Size? _view;

  late GuideShape _shape = widget.type.shape;

  /// The front, once taken, while the back is being lined up.
  String? _front;

  bool get _onBack => widget.backOnly || _front != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The circle maths assumes an upright phone, so hold portrait while open.
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(const []);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The camera has to be released when the app goes to the background and
    // opened again on return, or Android hands back a frozen preview.
    final c = _controller;
    if (state == AppLifecycleState.inactive && c != null) {
      _controller = null;
      c.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed && _controller == null && _error == null) {
      _start();
    }
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return _fail('No camera is available on this device.');
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      // veryHigh (1080p): chip details and dealer names need the extra sharpness.
      final c = CameraController(back, ResolutionPreset.veryHigh, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      try {
        await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } on CameraException {
        // Not every platform can lock it; the photo is still turned upright below.
      }
      double minZ = 1, maxZ = 1;
      try {
        minZ = await c.getMinZoomLevel();
        maxZ = math.min(await c.getMaxZoomLevel(), 8);
      } on CameraException {
        // No zoom on this camera: the buttons stay disabled.
      }
      setState(() {
        _controller = c;
        _minZoom = minZ;
        _maxZoom = math.max(minZ, maxZ);
        _zoom = minZ;
        _error = null;
      });
      await _setZoom(ChipCameraScreen.startZoom);
      await _focusOnItem();
    } on CameraException catch (e) {
      _fail(_messageFor(e.code));
    } on MissingPluginException {
      _fail('Taking photos is not supported on this device.');
    }
  }

  static String _messageFor(String code) => switch (code) {
    'CameraAccessDenied' ||
    'CameraAccessDeniedWithoutPrompt' ||
    'CameraAccessRestricted' => 'Camera access is off. Turn it on in Settings to take a photo.',
    _ => "Couldn't open the camera.",
  };

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  /// Continuous auto-focus, aimed at the middle of the guide. Without a focus
  /// point the phone often focuses on the table behind a close-up chip.
  Future<void> _focusOnItem() async {
    final center = _guideCenter, view = _view;
    if (center == null || view == null) return;
    await _focusAt(center, view, showRing: false);
  }

  Future<void> _focusAt(Offset point, Size view, {bool showRing = true}) async {
    final c = _controller;
    final size = c?.value.previewSize;
    if (c == null || !c.value.isInitialized || size == null) return;
    final upright = Size(math.min(size.width, size.height), math.max(size.width, size.height));
    final p = ChipCameraScreen.previewPointFor(view: view, point: point, preview: upright);
    if (showRing) {
      setState(() => _focusRing = point);
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted && _focusRing == point) setState(() => _focusRing = null);
      });
    }
    try {
      await c.setFocusMode(FocusMode.auto);
      if (c.value.focusPointSupported) await c.setFocusPoint(p);
      if (c.value.exposurePointSupported) await c.setExposurePoint(p);
    } catch (_) {
      // Fixed-focus cameras and some platforms can't set focus; the shot still works.
    }
  }

  Future<void> _setZoom(double z) async {
    final c = _controller;
    if (c == null) return;
    final next = z.clamp(_minZoom, _maxZoom);
    if (next == _zoom) return;
    setState(() => _zoom = next);
    try {
      await c.setZoomLevel(next);
    } on CameraException {
      // Ignore: the preview just stays at the old zoom.
    }
  }

  /// Zooms with the buttons and focuses again: the distance usually changes too.
  Future<void> _zoomBy(double step) async {
    await _setZoom(_zoom + step);
    await _focusOnItem();
  }

  /// Moves on to the back when the item has one, otherwise closes with the photos.
  void _use(String path) {
    if (!mounted) return;
    if (!widget.backOnly && _front == null && widget.type.hasBack) {
      setState(() => _front = path);
      _focusOnItem();
      return;
    }
    Navigator.pop<ItemPhotos>(context, _front == null ? (front: path, back: null) : (front: _front!, back: path));
  }

  Future<void> _shoot(Size view, Rect guide) async {
    final c = _controller;
    if (c == null || _busy || c.value.isTakingPicture) return;
    setState(() => _busy = true);
    try {
      final shot = await c.takePicture();
      final out = await compute(
        cropChipPhoto,
        ChipCropJob(
          source: shot.path,
          target: '${shot.path}.chip.jpg',
          view: view,
          guide: guide,
        ),
      );
      _use(out);
    } on CameraException catch (e) {
      _snack(_messageFor(e.code));
    } catch (_) {
      _snack("Couldn't save that photo. Try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _gallery() async {
    final path = await ImageSourceSheet.capture(context, ImageSource.gallery);
    if (path == null || !mounted) return;
    // Without a working camera, don't strand the user on a back photo step.
    if (_error != null && _front == null) return Navigator.pop<ItemPhotos>(context, (front: path, back: null));
    _use(path);
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.surfaceAlt,
          content: Text(message, style: AppText.body.copyWith(fontSize: 12.8.sp)),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.black,
      body: LayoutBuilder(
        builder: (context, box) {
          final view = box.biggest;
          final rectangle = _shape == GuideShape.rectangle;
          final guideWidth = rectangle ? view.width - 40.w : math.min(ChipCameraScreen.circleDesign.w, view.width - 64.w);
          final guideHeight = rectangle ? guideWidth / ChipCameraScreen.plateRatio : guideWidth;
          final center = Offset(view.width / 2, view.height * ChipCameraScreen.circleCenterY);
          final guide = Rect.fromCenter(center: center, width: guideWidth, height: guideHeight);
          final noun = widget.type.label.toLowerCase();
          final c = _controller;
          final ready = c != null && c.value.isInitialized;
          _guideCenter = center;
          _view = view;

          return Stack(
            children: [
              if (ready)
                Positioned.fill(
                  child: GestureDetector(
                    onTapUp: (d) => _focusAt(d.localPosition, view),
                    onScaleStart: (_) => _pinchStartZoom = _zoom,
                    onScaleUpdate: (d) {
                      if (d.pointerCount > 1) _setZoom(_pinchStartZoom * d.scale);
                    },
                    child: _CoverPreview(controller: c),
                  ),
                ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _GuidePainter(guide: guide, shape: _shape)),
                ),
              ),
              if (_focusRing != null)
                Positioned(
                  left: _focusRing!.dx - 32.w,
                  top: _focusRing!.dy - 32.w,
                  child: IgnorePointer(
                    child: Container(
                      width: 64.w,
                      height: 64.w,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.white, width: 1.5),
                      ),
                    ),
                  ),
                ),
              if (_error != null)
                Positioned.fill(child: _Unavailable(message: _error!, onGallery: _gallery))
              else if (!ready)
                const Center(child: CircularProgressIndicator(color: AppColors.white)),
              // Close and hint.
              Positioned(
                top: pad.top + 12.h,
                left: 8.w,
                right: 8.w,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close, size: 24.sp, color: AppColors.white),
                    ),
                    Expanded(
                      child: Text(
                        _onBack ? 'Back Side' : 'Scan ${widget.type.label}',
                        textAlign: TextAlign.center,
                        style: AppText.h1.copyWith(fontSize: 20.sp),
                      ),
                    ),
                    SizedBox(width: 48.w),
                  ],
                ),
              ),
              if (_error == null)
                Positioned(
                  top: guide.bottom + 18.h,
                  left: 30.w,
                  right: 30.w,
                  child: Column(
                    children: [
                      Text(
                        _onBack
                            ? 'Now turn it over and fit the back inside'
                            : 'Fit the $noun inside the ${rectangle ? 'rectangle' : 'circle'} · tap to focus',
                        textAlign: TextAlign.center,
                        style: AppText.body.copyWith(fontSize: 14.sp, color: AppColors.white),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        'Blurry? Move the phone back and zoom in.',
                        textAlign: TextAlign.center,
                        style: AppText.bodyDim.copyWith(fontSize: 12.sp),
                      ),
                      SizedBox(height: 12.h),
                      _ShapeSwitch(shape: _shape, onChanged: (s) => setState(() => _shape = s)),
                    ],
                  ),
                ),
              if (ready)
                Positioned(
                  // On the circle's edge; above a plate, so it never covers it.
                  left: rectangle ? view.width - 84.w : guide.right - 34.w,
                  top: rectangle ? guide.top - 176.h : center.dy - 82.h,
                  child: _ZoomControls(
                    zoom: _zoom,
                    canZoomIn: _zoom < _maxZoom,
                    canZoomOut: _zoom > _minZoom,
                    onIn: () => _zoomBy(ChipCameraScreen.zoomStep),
                    onOut: () => _zoomBy(-ChipCameraScreen.zoomStep),
                  ),
                ),
              // Gallery, shutter.
              Positioned(
                left: 0,
                right: 0,
                bottom: pad.bottom + 28.h,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _RoundButton(
                      tooltip: 'Choose from gallery',
                      icon: Icons.photo_library_outlined,
                      onTap: _gallery,
                    ),
                    _Shutter(
                      busy: _busy,
                      onTap: ready && _error == null ? () => _shoot(view, guide) : null,
                    ),
                    if (_front == null)
                      SizedBox(width: 52.w)
                    else
                      SizedBox(
                        width: 52.w,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _busy ? null : () => Navigator.pop<ItemPhotos>(context, (front: _front!, back: null)),
                          child: Text('Skip', textAlign: TextAlign.center, style: AppText.button.copyWith(fontSize: 15.sp)),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// What [cropChipPhoto] needs. Sent to a background isolate.
class ChipCropJob {
  const ChipCropJob({
    required this.source,
    required this.target,
    required this.view,
    required this.guide,
  });

  final String source;
  final String target;
  final Size view;
  final Rect guide;
}

/// Turns the shot upright, cuts out the box under the guide, shrinks it to
/// the app's upload size and writes a JPEG. Returns the new file's path.
Future<String> cropChipPhoto(ChipCropJob job) async {
  final decoded = img.decodeImage(await File(job.source).readAsBytes());
  if (decoded == null) throw const FormatException('Unreadable photo');
  final upright = img.bakeOrientation(decoded);
  final r = ChipCameraScreen.cropRectFor(
    view: job.view,
    guide: job.guide,
    photo: Size(upright.width.toDouble(), upright.height.toDouble()),
  );
  var out = img.copyCrop(
    upright,
    x: r.left.round(),
    y: r.top.round(),
    width: r.width.floor(),
    height: r.height.floor(),
  );
  final maxSide = ImageSourceSheet.uploadMaxSide.toInt();
  if (out.width > maxSide) out = img.copyResize(out, width: maxSide);
  await File(job.target).writeAsBytes(img.encodeJpg(out, quality: ImageSourceSheet.uploadQuality));
  return job.target;
}

/// The preview scaled to cover the whole screen, cropped at the edges, the
/// same way [ChipCameraScreen.cropRectFor] assumes.
class _CoverPreview extends StatelessWidget {
  const _CoverPreview({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.previewSize;
    // previewSize is reported landscape; on an upright phone it is shown turned.
    final w = size == null ? 3.0 : math.min(size.width, size.height);
    final h = size == null ? 4.0 : math.max(size.width, size.height);
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(width: w, height: h, child: CameraPreview(controller)),
      ),
    );
  }
}

/// Darkens everything outside the guide and draws its white outline.
class _GuidePainter extends CustomPainter {
  _GuidePainter({required this.guide, required this.shape});

  final Rect guide;
  final GuideShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = shape == GuideShape.circle
        ? (Path()..addOval(guide))
        : (Path()..addRRect(RRect.fromRectAndRadius(guide, const Radius.circular(14))));
    final hole = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(outline, Offset.zero);
    canvas.drawPath(hole, Paint()..color = AppColors.black.withValues(alpha: 0.6));
    canvas.drawPath(
      outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = AppColors.white,
    );
  }

  @override
  bool shouldRepaint(_GuidePainter old) => old.guide != guide || old.shape != shape;
}

/// Circle / rectangle choice under the guide.
class _ShapeSwitch extends StatelessWidget {
  const _ShapeSwitch({required this.shape, required this.onChanged});

  final GuideShape shape;
  final ValueChanged<GuideShape> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(3.w),
      decoration: BoxDecoration(color: const Color(0xFF2A2A2C), borderRadius: BorderRadius.circular(20.r)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label, icon) in const [
            (GuideShape.circle, 'Circle', Icons.circle_outlined),
            (GuideShape.rectangle, 'Rectangle', Icons.crop_16_9_rounded),
          ])
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(value),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                decoration: BoxDecoration(
                  color: value == shape ? AppColors.redSolid : null,
                  borderRadius: BorderRadius.circular(18.r),
                ),
                child: Row(
                  children: [
                    Icon(icon, size: 15.sp, color: AppColors.white),
                    SizedBox(width: 6.w),
                    Text(label, style: AppText.button.copyWith(fontSize: 12.8.sp)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ZoomControls extends StatelessWidget {
  const _ZoomControls({
    required this.zoom,
    required this.canZoomIn,
    required this.canZoomOut,
    required this.onIn,
    required this.onOut,
  });

  final double zoom;
  final bool canZoomIn, canZoomOut;
  final VoidCallback onIn, onOut;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _RoundButton(tooltip: 'Zoom in', icon: Icons.add, onTap: canZoomIn ? onIn : null, size: 64),
        SizedBox(height: 10.h),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 5.h),
          decoration: BoxDecoration(
            color: const Color(0xFF2A2A2C),
            borderRadius: BorderRadius.circular(20.r),
          ),
          child: Text(
            '${zoom.toStringAsFixed(1)}×',
            style: AppText.button.copyWith(fontSize: 13.sp),
          ),
        ),
        SizedBox(height: 10.h),
        _RoundButton(tooltip: 'Zoom out', icon: Icons.remove, onTap: canZoomOut ? onOut : null, size: 64),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.tooltip, required this.icon, required this.onTap, this.size = 52});

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size.w,
          height: size.w,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF2A2A2C).withValues(alpha: enabled ? 0.95 : 0.5),
          ),
          child: Icon(
            icon,
            size: (size * 0.42).sp,
            color: AppColors.white.withValues(alpha: enabled ? 1 : 0.35),
          ),
        ),
      ),
    );
  }
}

class _Shutter extends StatelessWidget {
  const _Shutter({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Take photo',
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          width: 78.w,
          height: 78.w,
          padding: EdgeInsets.all(5.w),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.white, width: 3),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: onTap == null ? null : AppColors.redGradient,
              color: onTap == null ? AppColors.white.withValues(alpha: 0.25) : null,
            ),
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.white),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// Shown when the camera can't be used: says why and offers the gallery.
class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.message, required this.onGallery});

  final String message;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 36.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.no_photography_outlined, size: 40.sp, color: AppColors.white),
            SizedBox(height: 16.h),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(fontSize: 14.sp, color: AppColors.white),
            ),
            SizedBox(height: 20.h),
            TextButton(
              onPressed: onGallery,
              child: Text(
                'Choose from gallery',
                style: AppText.button.copyWith(fontSize: 14.sp, color: AppColors.redSolid),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
