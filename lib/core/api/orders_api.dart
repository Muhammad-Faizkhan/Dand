import 'api_client.dart';

/// A saved delivery address (`/api/shipping-addresses`).
class ShippingAddress {
  ShippingAddress({
    required this.id,
    required this.fullName,
    required this.line1,
    this.line2,
    required this.city,
    required this.state,
    required this.zip,
    required this.country,
    this.phone,
    this.isDefault = false,
  });

  factory ShippingAddress.fromJson(Map<String, dynamic> json) => ShippingAddress(
    id: json['id'] as int,
    fullName: json['fullName'] as String? ?? '',
    line1: json['line1'] as String? ?? '',
    line2: json['line2'] as String?,
    city: json['city'] as String? ?? '',
    state: json['state'] as String? ?? '',
    zip: json['zip'] as String? ?? '',
    country: json['country'] as String? ?? 'US',
    phone: json['phone'] as String?,
    isDefault: json['isDefault'] as bool? ?? false,
  );

  final int id;
  final String fullName;
  final String line1;
  final String? line2;
  final String city;
  final String state;
  final String zip;
  final String country;
  final String? phone;
  final bool isDefault;

  String get singleLine => [line1, if (line2 != null && line2!.isNotEmpty) line2, '$city, $state $zip'].join(', ');
}

enum OrderStatus { pending, paid, shipped, delivered, cancelled }

/// One purchase of a chip from another user.
class ApiOrder {
  ApiOrder({
    required this.id,
    required this.status,
    required this.payoutStatus,
    required this.totalCents,
    required this.buyerId,
    required this.sellerId,
    required this.buyerName,
    required this.sellerName,
    required this.itemName,
    this.imageUrl,
    this.trackingNumber,
    this.address,
    required this.createdAt,
    this.shippedAt,
    this.deliveredAt,
  });

  factory ApiOrder.fromJson(Map<String, dynamic> json) {
    final items = (json['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final item = items.isEmpty ? null : items.first['item'] as Map<String, dynamic>?;
    final images = (item?['images'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    String name(Object? user) {
      final u = user as Map<String, dynamic>?;
      final full = u?['fullName'] as String?;
      return (full != null && full.isNotEmpty) ? full : (u?['username'] as String? ?? '');
    }

    DateTime? date(Object? v) => v == null ? null : DateTime.tryParse(v as String)?.toLocal();
    final address = json['shippingAddress'] as Map<String, dynamic>?;

    return ApiOrder(
      id: json['id'] as int,
      status: OrderStatus.values.firstWhere(
        (s) => s.name.toUpperCase() == json['status'],
        orElse: () => OrderStatus.pending,
      ),
      payoutStatus: json['payoutStatus'] as String? ?? 'NONE',
      totalCents: json['totalCents'] as int? ?? 0,
      buyerId: json['buyerId'] as int,
      sellerId: json['sellerId'] as int,
      buyerName: name(json['buyer']),
      sellerName: name(json['seller']),
      itemName: item?['title'] as String? ?? 'Chip',
      imageUrl: images.isEmpty ? null : images.first['url'] as String?,
      trackingNumber: json['trackingNumber'] as String?,
      address: address == null ? null : ShippingAddress.fromJson(address),
      createdAt: date(json['createdAt']) ?? DateTime.now(),
      shippedAt: date(json['shippedAt']),
      deliveredAt: date(json['deliveredAt']),
    );
  }

  final int id;
  final OrderStatus status;

  /// NONE, HELD, READY, RELEASED or REFUNDED: where the seller's money is.
  final String payoutStatus;
  final int totalCents;
  final int buyerId;
  final int sellerId;
  final String buyerName;
  final String sellerName;
  final String itemName;
  final String? imageUrl;
  final String? trackingNumber;
  final ShippingAddress? address;
  final DateTime createdAt;
  final DateTime? shippedAt;
  final DateTime? deliveredAt;

  String get number => '#DD-$id';
  String get total => '\$${(totalCents / 100).toStringAsFixed(2)}';
}

/// What checkout returns: the order plus what the Stripe payment sheet needs.
typedef CheckoutResult = ({int orderId, String? clientSecret, String? publishableKey});

/// The seller's sales money, separate from points (`/api/payouts`).
class SalesBalance {
  SalesBalance({
    required this.pendingCents,
    required this.readyCents,
    required this.paidOutCents,
    required this.connected,
    required this.payoutsEnabled,
  });

  factory SalesBalance.fromJson(Map<String, dynamic> json) {
    final account = json['payoutAccount'] as Map<String, dynamic>? ?? const {};
    return SalesBalance(
      pendingCents: json['pendingCents'] as int? ?? 0,
      readyCents: json['readyCents'] as int? ?? 0,
      paidOutCents: json['paidOutCents'] as int? ?? 0,
      connected: account['connected'] as bool? ?? false,
      payoutsEnabled: account['payoutsEnabled'] as bool? ?? false,
    );
  }

  static final empty = SalesBalance(pendingCents: 0, readyCents: 0, paidOutCents: 0, connected: false, payoutsEnabled: false);

  final int pendingCents;
  final int readyCents;
  final int paidOutCents;
  final bool connected;
  final bool payoutsEnabled;

  bool get hasSales => pendingCents + readyCents + paidOutCents > 0;
}

class OrdersApi {
  OrdersApi(this.client);

  final ApiClient client;

  Future<List<ShippingAddress>> addresses() async {
    final data = await client.get('/api/shipping-addresses') as List<dynamic>;
    return data.map((a) => ShippingAddress.fromJson(a as Map<String, dynamic>)).toList();
  }

  Future<ShippingAddress> addAddress({
    required String fullName,
    required String line1,
    String? line2,
    required String city,
    required String state,
    required String zip,
    required String country,
    String? phone,
    bool isDefault = false,
  }) async {
    final data = await client.post('/api/shipping-addresses', body: {
      'fullName': fullName,
      'line1': line1,
      if (line2 != null && line2.isNotEmpty) 'line2': line2,
      'city': city,
      'state': state,
      'zip': zip,
      'country': country,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      'isDefault': isDefault,
    });
    return ShippingAddress.fromJson(data as Map<String, dynamic>);
  }

  Future<CheckoutResult> checkout({required int listingId, required int shippingAddressId}) async {
    final data = await client.post('/api/orders/checkout', body: {
      'listingId': listingId,
      'shippingAddressId': shippingAddressId,
    }) as Map<String, dynamic>;
    final payment = data['payment'] as Map<String, dynamic>?;
    return (
      orderId: data['id'] as int,
      clientSecret: payment?['clientSecret'] as String?,
      publishableKey: payment?['publishableKey'] as String?,
    );
  }

  /// The buyer closed the payment sheet: cancel the unpaid order and free the listing.
  Future<void> abandon(int orderId) => client.post('/api/orders/$orderId/abandon');

  Future<ApiOrder> order(int id) async =>
      ApiOrder.fromJson(await client.get('/api/orders/$id') as Map<String, dynamic>);

  /// Seller: SHIPPED (with tracking) or CANCELLED. Buyer: DELIVERED.
  Future<ApiOrder> advance(int id, String status, {String? trackingNumber}) async {
    await client.post('/api/orders/$id/advance', body: {
      'status': status,
      if (trackingNumber != null && trackingNumber.isNotEmpty) 'trackingNumber': trackingNumber,
    });
    return order(id);
  }

  Future<SalesBalance> salesBalance() async =>
      SalesBalance.fromJson(await client.get('/api/payouts') as Map<String, dynamic>);

  /// Stripe-hosted page where the seller adds bank and ID details.
  Future<String> payoutSetupUrl({String country = 'US'}) async {
    final data = await client.post('/api/payouts/onboard', body: {'country': country}) as Map<String, dynamic>;
    return data['url'] as String;
  }

  /// The seller's Stripe Express dashboard (payout history, bank details).
  Future<String> payoutDashboardUrl() async {
    final data = await client.post('/api/payouts/dashboard') as Map<String, dynamic>;
    return data['url'] as String;
  }
}
