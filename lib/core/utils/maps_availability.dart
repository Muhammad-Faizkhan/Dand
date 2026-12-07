import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether the native Google Maps SDK was given an API key.
///
/// On iOS, creating a Google map without a key aborts the whole app, so the map
/// screen falls back to the OpenStreetMap view when `ios/Flutter/Secrets.xcconfig`
/// is missing. Android only shows a blank map in that case, so it is always ready.
class MapsAvailability {
  MapsAvailability._();

  static const _channel = MethodChannel('dandcollection/maps');

  static bool _googleReady = true;

  /// Read once at startup by [init]; true everywhere except a key-less iOS build.
  static bool get googleReady => _googleReady;

  static Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      _googleReady = await _channel.invokeMethod<bool>('hasApiKey') ?? false;
    } catch (_) {
      // No answer from the native side: assume no key rather than risk the crash.
      _googleReady = false;
    }
  }
}
