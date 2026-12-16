import 'package:flutter/foundation.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import '../core/api/api_client.dart';
import '../core/api/orders_api.dart';
import '../models/models.dart';

enum PayOutcome { paid, cancelled, failed }

typedef PayResult = ({PayOutcome outcome, int? orderId, String? message});

/// Buy Now: Shipping (pick an address) -> Payment (Stripe payment sheet) -> Order placed.
///
/// The buyer pays DanD by card. The money is held until the buyer confirms the
/// chip arrived; then an admin releases it to the seller.
class CheckoutController extends ChangeNotifier {
  ChipItem? item;

  List<ShippingAddress> addresses = [];
  int? selectedAddressId;
  bool loadingAddresses = false;
  String? addressError;
  bool paying = false;

  ShippingAddress? get selectedAddress {
    for (final a in addresses) {
      if (a.id == selectedAddressId) return a;
    }
    return null;
  }

  double get total => item?.price ?? 0;

  /// Starts a fresh checkout for [c]; the previous one is forgotten.
  void start(ChipItem c) {
    item = c;
    paying = false;
    notifyListeners();
  }

  void selectAddress(int id) {
    selectedAddressId = id;
    notifyListeners();
  }

  Future<void> loadAddresses(OrdersApi api) async {
    loadingAddresses = true;
    addressError = null;
    notifyListeners();
    try {
      addresses = await api.addresses();
      if (selectedAddress == null && addresses.isNotEmpty) {
        selectedAddressId = addresses.firstWhere((a) => a.isDefault, orElse: () => addresses.first).id;
      }
    } on ApiException catch (e) {
      addressError = e.message;
    } finally {
      loadingAddresses = false;
      notifyListeners();
    }
  }

  void addressAdded(ShippingAddress address) {
    addresses = [...addresses, address];
    selectedAddressId = address.id;
    notifyListeners();
  }

  /// Creates the order, then shows Stripe's payment sheet for it.
  Future<PayResult> pay(OrdersApi api) async {
    final listingId = item?.listingId;
    final addressId = selectedAddressId;
    if (listingId == null) {
      return (outcome: PayOutcome.failed, orderId: null, message: "This chip isn't listed for sale.");
    }
    if (addressId == null) {
      return (outcome: PayOutcome.failed, orderId: null, message: 'Choose a shipping address first.');
    }

    paying = true;
    notifyListeners();
    int? orderId;
    try {
      final checkout = await api.checkout(listingId: listingId, shippingAddressId: addressId);
      orderId = checkout.orderId;
      final secret = checkout.clientSecret;
      // No client secret means the server's test mode already marked the order paid.
      if (secret != null) {
        final key = checkout.publishableKey;
        if (key == null || key.isEmpty) {
          await api.abandon(orderId).catchError((_) {});
          return (outcome: PayOutcome.failed, orderId: null, message: "Card payments aren't set up yet.");
        }
        if (Stripe.publishableKey != key) {
          Stripe.publishableKey = key;
          await Stripe.instance.applySettings();
        }
        await Stripe.instance.initPaymentSheet(
          paymentSheetParameters: SetupPaymentSheetParameters(
            paymentIntentClientSecret: secret,
            merchantDisplayName: 'DAN D Collection',
            billingDetails: BillingDetails(name: selectedAddress?.fullName),
          ),
        );
        await Stripe.instance.presentPaymentSheet();
      }
      return (outcome: PayOutcome.paid, orderId: orderId, message: null);
    } on StripeException catch (e) {
      // Put the chip back on sale straight away instead of holding it for 30 minutes.
      if (orderId != null) await api.abandon(orderId).catchError((_) {});
      final cancelled = e.error.code == FailureCode.Canceled;
      return (
        outcome: cancelled ? PayOutcome.cancelled : PayOutcome.failed,
        orderId: null,
        message: cancelled ? null : (e.error.localizedMessage ?? 'Payment failed. Try again.'),
      );
    } on ApiException catch (e) {
      return (outcome: PayOutcome.failed, orderId: null, message: e.message);
    } catch (e) {
      // The payment sheet couldn't start (a bad key, a platform error). Free the
      // chip and say so, rather than leaving it on hold with no message.
      debugPrint('Payment sheet failed: $e');
      if (orderId != null) await api.abandon(orderId).catchError((_) {});
      return (outcome: PayOutcome.failed, orderId: null, message: "Couldn't start the card payment. Try again.");
    } finally {
      paying = false;
      notifyListeners();
    }
  }
}
