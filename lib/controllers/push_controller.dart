import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/api/api_client.dart';
import '../core/routes/app_routes.dart';
import '../firebase_options.dart';

/// Push notifications through Firebase Cloud Messaging (Firebase forwards to APNs on iPhone).
///
/// After sign-in: asks permission, registers this phone's token with the backend
/// (`POST /api/users/me/device-tokens`) and keeps it current. Tapping a notification opens the
/// matching screen. On logout the token is removed so the phone stops getting this user's pushes.
class PushController extends ChangeNotifier {
  PushController({this.client, required this.navigatorKey, this.onForegroundMessage});

  final ApiClient? client;
  final GlobalKey<NavigatorState> navigatorKey;

  /// Called when a push arrives while the app is open (e.g. refresh the notifications list).
  final void Function(RemoteMessage message)? onForegroundMessage;

  static bool get platformSupported => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  bool get live => client != null && platformSupported && DefaultFirebaseOptions.currentPlatform != null;

  String? _token;
  final List<StreamSubscription<dynamic>> _subs = [];
  bool _started = false;

  /// Whether the user allowed notifications (null until asked).
  bool? permitted;

  Future<void> start() async {
    if (!live || _started) return;
    _started = true;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      final messaging = FirebaseMessaging.instance;

      final settings = await messaging.requestPermission(alert: true, badge: true, sound: true);
      permitted = settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      notifyListeners();
      if (permitted != true) return;

      // iPhone: also show the banner while the app is open.
      await messaging.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);

      var canGetToken = true;
      if (Platform.isIOS) {
        // The FCM token needs the APNs token first; it can take a moment after permission.
        String? apns;
        for (var i = 0; i < 10 && (apns = await messaging.getAPNSToken()) == null; i++) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        // Still none: getToken() would throw. Skip it; onTokenRefresh fires once APNs arrives.
        canGetToken = apns != null;
        if (!canGetToken) debugPrint('Push: no APNs token yet, waiting for onTokenRefresh');
      }
      _subs.add(messaging.onTokenRefresh.listen(_register));
      if (canGetToken) {
        final token = await messaging.getToken();
        if (token != null) await _register(token);
      }

      _subs.add(FirebaseMessaging.onMessage.listen((m) => onForegroundMessage?.call(m)));
      _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(_open));
      final initial = await messaging.getInitialMessage();
      if (initial != null) _open(initial);
    } catch (e) {
      // Push is a convenience: the in-app notifications list still works without it.
      debugPrint('Push setup failed: $e');
    }
  }

  /// Before logout: forget this phone so the next person signed in on it doesn't get these pushes.
  Future<void> stop() async {
    final token = _token;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    _started = false;
    _token = null;
    if (token == null || client == null) return;
    try {
      await client!.delete('/api/users/me/device-tokens', body: {'token': token});
    } on ApiException {
      // The server drops tokens it can't deliver to anyway.
    }
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  Future<void> _register(String token) async {
    _token = token;
    try {
      await client?.post('/api/users/me/device-tokens', body: {'token': token, 'platform': Platform.isIOS ? 'ios' : 'android'});
    } on ApiException {
      // Retried on the next token refresh or sign-in.
    }
  }

  /// Opens the screen a notification is about.
  void _open(RemoteMessage message) {
    final type = message.data['type'] as String? ?? '';
    final route = switch (type) {
      'new_message' => AppRoutes.messages,
      final t when t.startsWith('trade_') => AppRoutes.ordersTrade,
      final t when t.startsWith('order_') => AppRoutes.ordersPurchase,
      _ => AppRoutes.notifications,
    };
    navigatorKey.currentState?.pushNamed(route);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
