import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart' show ReplacementMode;
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import '../core/api/api_client.dart';

/// What happened to a purchase the user started.
enum StoreOutcome { subscribed, cancelled, pending, failed }

/// Silver / Gold / Platinum as App Store and Google Play subscriptions.
///
/// The app never decides on its own that someone has paid: every purchase or
/// restore is sent to `POST /api/subscriptions/iap/verify`, which asks Apple or
/// Google, and only then is the store transaction finished. Unfinished ones are
/// replayed by the store on the next launch, so nothing paid for is lost.
class StoreController extends ChangeNotifier {
  StoreController({this.client});

  final ApiClient? client;

  /// True on iPhone/iPad and Android; everywhere else the plan screens keep their test-mode flow.
  static bool get platformSupported => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  /// Product IDs the backend sells (dand_silver_yearly, …), used to spot our own past purchases.
  static const knownProducts = {'dand_silver_yearly', 'dand_gold_yearly', 'dand_platinum_yearly'};

  InAppPurchase? _iap;
  StreamSubscription<List<PurchaseDetails>>? _updates;
  bool _available = false;
  final Map<String, ProductDetails> _products = {};

  Completer<StoreOutcome>? _waiting;
  String? _waitingFor;
  int _restored = 0;

  /// The store's or server's last error, ready to show.
  String? error;

  bool get available => _available;
  bool get live => client != null && platformSupported;

  ProductDetails? product(String? id) => id == null ? null : _products[id];

  /// Called after sign-in. Starts listening first, so purchases left unfinished last time are handled.
  Future<void> start() async {
    if (!live || _updates != null) return;
    final iap = _iap = InAppPurchase.instance;
    _updates = iap.purchaseStream.listen(_onUpdates, onError: (Object e) {
      error = 'The store reported a problem. Try again.';
      notifyListeners();
    });
    _available = await iap.isAvailable();
    notifyListeners();
  }

  /// Fetches localized prices for the given product IDs (shown instead of the API's USD prices).
  Future<void> loadProducts(Iterable<String> ids) async {
    await start();
    final iap = _iap;
    if (iap == null || !_available) return;
    final missing = ids.where((id) => !_products.containsKey(id)).toSet();
    if (missing.isEmpty) return;
    final response = await iap.queryProductDetails(missing);
    for (final p in response.productDetails) {
      // Google lists one entry per offer; keep the first (the base plan).
      _products.putIfAbsent(p.id, () => p);
    }
    notifyListeners();
  }

  /// Opens the store's payment sheet for [productId] and waits for the server to confirm it.
  Future<StoreOutcome> buy(String productId) async {
    error = null;
    await loadProducts([productId]);
    final iap = _iap;
    final details = _products[productId];
    if (iap == null || !_available || details == null) {
      error = Platform.isIOS
          ? 'The App Store isn’t available right now. Try again later.'
          : 'Google Play isn’t available right now. Try again later.';
      notifyListeners();
      return StoreOutcome.failed;
    }
    _waiting = Completer<StoreOutcome>();
    _waitingFor = productId;
    try {
      final param = Platform.isAndroid ? await _androidParam(iap, details) : PurchaseParam(productDetails: details);
      final started = await iap.buyNonConsumable(purchaseParam: param);
      if (!started) _finishWaiting(productId, StoreOutcome.failed);
    } catch (e) {
      error = 'Couldn’t start the purchase. Try again.';
      _finishWaiting(productId, StoreOutcome.failed);
    }
    // Ask-to-Buy and slow cards can take a while; the store finishes it later if so.
    return _waiting!.future.timeout(const Duration(minutes: 5), onTimeout: () => StoreOutcome.pending);
  }

  /// Apple requires a Restore button. Returns how many subscriptions the server accepted.
  Future<int> restore() async {
    error = null;
    await start();
    final iap = _iap;
    if (iap == null || !_available) return 0;
    _restored = 0;
    await iap.restorePurchases();
    // Restored purchases arrive on the stream; give them a moment to be verified.
    await Future<void>.delayed(const Duration(seconds: 4));
    return _restored;
  }

  /// On Android, buying a different tier while subscribed must replace the old one, or the user pays twice.
  Future<PurchaseParam> _androidParam(InAppPurchase iap, ProductDetails details) async {
    final addition = iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final past = await addition.queryPastPurchases();
    GooglePlayPurchaseDetails? old;
    for (final p in past.pastPurchases) {
      if (knownProducts.contains(p.productID) && p.productID != details.id) old = p;
    }
    return GooglePlayPurchaseParam(
      productDetails: details,
      changeSubscriptionParam: old == null
          ? null
          : ChangeSubscriptionParam(oldPurchaseDetails: old, replacementMode: ReplacementMode.withTimeProration),
    );
  }

  Future<void> _onUpdates(List<PurchaseDetails> updates) async {
    for (final p in updates) {
      switch (p.status) {
        case PurchaseStatus.pending:
          break; // e.g. Ask to Buy, or a cash payment in some countries
        case PurchaseStatus.canceled:
          await _complete(p);
          _finishWaiting(p.productID, StoreOutcome.cancelled);
        case PurchaseStatus.error:
          error = p.error?.message ?? 'The purchase didn’t go through.';
          await _complete(p);
          _finishWaiting(p.productID, StoreOutcome.failed);
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final ok = await _verify(p);
          if (ok != null) await _complete(p); // null = server unreachable: keep it for next launch
          if (ok == true && p.status == PurchaseStatus.restored) _restored++;
          _finishWaiting(p.productID, ok == true ? StoreOutcome.subscribed : StoreOutcome.failed);
      }
    }
    notifyListeners();
  }

  /// true = entitled, false = the server checked and refused, null = couldn't reach it.
  Future<bool?> _verify(PurchaseDetails p) async {
    final c = client;
    if (c == null) return null;
    final body = <String, dynamic>{
      'platform': Platform.isIOS ? 'ios' : 'android',
      'productId': p.productID,
      if (Platform.isIOS) 'transactionId': p.purchaseID,
      if (Platform.isAndroid) 'purchaseToken': p.verificationData.serverVerificationData,
    };
    try {
      final res = await c.post('/api/subscriptions/iap/verify', body: body) as Map<String, dynamic>;
      final entitled = res['entitled'] == true;
      if (!entitled) error = 'This subscription has ended. Choose a plan to subscribe again.';
      return entitled;
    } on ApiException catch (e) {
      error = e.message;
      if (e.statusCode == 0 || e.statusCode >= 500) return null;
      return false;
    }
  }

  Future<void> _complete(PurchaseDetails p) async {
    if (p.pendingCompletePurchase) await _iap?.completePurchase(p);
  }

  void _finishWaiting(String productId, StoreOutcome outcome) {
    final w = _waiting;
    // Any of our products counts: on iOS an upgrade can come back under the new tier.
    if (w == null || w.isCompleted) return;
    if (_waitingFor != productId && !knownProducts.contains(productId)) return;
    w.complete(outcome);
  }

  @override
  void dispose() {
    _updates?.cancel();
    super.dispose();
  }
}
