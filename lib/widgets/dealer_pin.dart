import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;

/// Map pin for a dealership: the client's marker set (Dec 2026), a teardrop in
/// the brand's colour with the brand code, plus small badges for a boutique
/// store (bag) and a dealer the user has checked in at (green check).
///
/// Every dealer is Harley-Davidson for now. Other brands get their colour and
/// code from the client's table (`_dealer_map/markers` notes) when the dealer
/// list carries a brand.
class DealerPinStyle {
  const DealerPinStyle({this.color = harleyOrange, this.code = 'HD', this.codeColor = const Color(0xFF151515)});

  static const harleyOrange = Color(0xFFF97316);

  final Color color;
  final String code;
  final Color codeColor;

  static const harley = DealerPinStyle();

  /// Size on screen, in logical pixels (the artwork is drawn on a 64x80 grid).
  static const Size size = Size(40, 50);
}

class DealerPinPainter extends CustomPainter {
  const DealerPinPainter({this.style = DealerPinStyle.harley, this.boutique = false, this.checkedIn = false});

  final DealerPinStyle style;
  final bool boutique;
  final bool checkedIn;

  static const _checkGreen = Color(0xFF12B76A);

  /// The teardrop from the marker package (64x80 viewBox), tip at (32, 77).
  static Path _drop() => Path()
    ..moveTo(32, 2)
    ..cubicTo(15.4, 2, 2, 15.4, 2, 32)
    ..cubicTo(2, 53, 32, 77, 32, 77)
    ..cubicTo(32, 77, 62, 53, 62, 32)
    ..cubicTo(62, 15.4, 48.6, 2, 32, 2)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 64, size.height / 80);
    final drop = _drop();
    canvas.drawShadow(drop, Colors.black, 3, false);
    canvas.drawPath(drop, Paint()..color = style.color);
    canvas.drawPath(
      drop,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
    _text(canvas, style.code, const Offset(32, 32), 19, style.codeColor);
    if (boutique) _badge(canvas, const Offset(12, 12), const Color(0xFF151515), Icons.shopping_bag);
    if (checkedIn) _badge(canvas, const Offset(52, 12), _checkGreen, Icons.check);
    canvas.restore();
  }

  void _badge(Canvas canvas, Offset center, Color fill, IconData icon) {
    canvas.drawCircle(center, 11, Paint()..color = Colors.white);
    canvas.drawCircle(center, 9, Paint()..color = fill);
    _icon(canvas, icon, center, 12, Colors.white);
  }

  static void _text(Canvas canvas, String text, Offset center, double fontSize, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: 'Inter', fontSize: fontSize, fontWeight: FontWeight.w800, color: color, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  static void _icon(Canvas canvas, IconData icon, Offset center, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontSize: size, fontFamily: icon.fontFamily, package: icon.fontPackage, color: color, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(DealerPinPainter old) => old.style != style || old.boutique != boutique || old.checkedIn != checkedIn;
}

/// The same pin as a Google Maps marker icon. Drawn once per look and cached.
class DealerPinBitmaps {
  DealerPinBitmaps._();

  static final Map<String, Future<gm.BitmapDescriptor>> _cache = {};

  static Future<gm.BitmapDescriptor> get({required bool boutique, required bool checkedIn, double pixelRatio = 3}) {
    final key = '$boutique-$checkedIn-$pixelRatio';
    return _cache[key] ??= _draw(boutique: boutique, checkedIn: checkedIn, pixelRatio: pixelRatio);
  }

  static Future<gm.BitmapDescriptor> _draw({required bool boutique, required bool checkedIn, required double pixelRatio}) async {
    const size = DealerPinStyle.size;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(pixelRatio);
    DealerPinPainter(boutique: boutique, checkedIn: checkedIn).paint(canvas, size);
    final image = await recorder.endRecording().toImage((size.width * pixelRatio).ceil(), (size.height * pixelRatio).ceil());
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return gm.BitmapDescriptor.bytes(
      Uint8List.view(png!.buffer),
      width: size.width,
      height: size.height,
    );
  }
}
