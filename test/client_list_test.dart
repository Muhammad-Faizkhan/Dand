import 'dart:convert';

import 'package:dandcollection/controllers/dealers_controller.dart';
import 'package:dandcollection/core/api/api_client.dart';
import 'package:dandcollection/core/api/token_store.dart';
import 'package:dandcollection/core/utils/route_math.dart';
import 'package:dandcollection/models/models.dart';
import 'package:dandcollection/widgets/dealer_pin.dart';
import 'package:dandcollection/widgets/dealer_sheet.dart';
import 'package:dandcollection/widgets/flip_chip_image.dart';
import 'package:dandcollection/widgets/ride_planner_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

// The client's list of 25 Dec 2026: map, route and flip points, so they stay fixed.

Map<String, Object?> _dealer(int id, String name, double lat, double lng, {Map<String, Object?> more = const {}}) =>
    {'id': id, 'name': name, 'address': 'Main St', 'lat': lat, 'lng': lng, 'closedAt': null, ...more};

DealersController _ctrl(List<Map<String, Object?>> dealers) => DealersController(
      client: ApiClient(
        tokens: MemoryTokenStore(),
        baseUrl: 'https://api.test',
        httpClient: MockClient((_) async => http.Response(jsonEncode(dealers), 200, headers: {'content-type': 'application/json'})),
      ),
    );

Widget _host(DealersController ctrl, Widget child) => ChangeNotifierProvider.value(
      value: ctrl,
      child: ScreenUtilInit(designSize: const Size(390, 844), builder: (_, _) => MaterialApp(home: Scaffold(body: child))),
    );

void main() {
  final indy = const LatLng(39.77, -86.16), louisville = const LatLng(38.25, -85.76);

  test('a pin takes its colour and letters from the server, or falls back to Harley', () {
    final kaw = Dealer.fromJson(_dealer(1, 'K', 1, 1, more: {'brandCode': 'KAW', 'brandColor': '#8BD341', 'brandTextColor': '#151515'}));
    expect(DealerPinStyle.of(kaw).color, const Color(0xFF8BD341));
    expect(DealerPinStyle.of(kaw).code, 'KAW');
    expect(DealerPinStyle.of(Dealer.fromJson(_dealer(2, 'H', 1, 1))), DealerPinStyle.harley);
    expect(DealerPinStyle.of(Dealer.fromJson(_dealer(3, 'X', 1, 1, more: {'brandCode': 'X', 'brandColor': 'oops'}))), DealerPinStyle.harley);
  });

  test('offsetFromLine measures how far off the way a dealer is', () {
    expect(offsetFromLine(indy, indy, louisville).off, closeTo(0, 0.1));
    final mid = LatLng((indy.latitude + louisville.latitude) / 2, (indy.longitude + louisville.longitude) / 2);
    expect(offsetFromLine(mid, indy, louisville).off, lessThan(1));
    // About 85 km west of the line, and past the end counts from the end.
    expect(offsetFromLine(LatLng(mid.latitude, mid.longitude - 1), indy, louisville).off, closeTo(84, 4));
    expect(offsetFromLine(const LatLng(37.25, -85.76), indy, louisville).off, closeTo(111, 2));
  });

  test('a ride lists open dealers on the way, in riding order, and makes a route of them', () async {
    final ctrl = _ctrl([
      _dealer(3, 'South', 38.4, -85.8),
      _dealer(1, 'Far west', 39, -88),
      _dealer(2, 'North', 39.6, -86.1),
      _dealer(4, 'Closed', 39.0, -85.95, more: {'closedAt': '2026-01-01T00:00:00Z'}),
    ]);
    await ctrl.planRide(indy, louisville, miles: 25);

    expect(ctrl.ride!.dealers.map((d) => d.name), ['North', 'South']);
    final q = ctrl.routeUri!.queryParameters;
    expect(q['origin'], '39.77,-86.16');
    expect(q['destination'], '38.25,-85.76');
    expect(q['waypoints'], '39.6,-86.1|38.4,-85.8');

    ctrl.clearRoute();
    expect(ctrl.ride, isNull);
    expect(ctrl.routeUri, isNull);
  });

  test('a route holds at most 9 stops and never the same dealer twice', () {
    final ctrl = _ctrl([]);
    for (var i = 0; i < 12; i++) {
      ctrl.toggleStop(Dealer.fromJson(_dealer(i, 'D$i', 40, -80.0 - i)));
    }
    expect(ctrl.stops, hasLength(9));
    ctrl.toggleStop(ctrl.stops.first);
    expect(ctrl.stops, hasLength(8));
    // No start given: Google starts from the phone's own location.
    expect(ctrl.routeUri!.queryParameters.containsKey('origin'), isFalse);
  });

  test('place suggestions read well', () {
    final p = DealersController.placeFromPhoton({
      'geometry': {'coordinates': [-103.5, 44.4]},
      'properties': {'name': 'Sturgis', 'city': 'Sturgis', 'state': 'South Dakota', 'country': 'United States', 'countrycode': 'US'},
    });
    expect(p.label, 'Sturgis, South Dakota');
    expect(p.at.latitude, 44.4);
  });

  testWidgets('tapping a dealer offers directions and adding it to the route', (tester) async {
    final ctrl = _ctrl([]);
    final dealer = Dealer.fromJson(_dealer(1, 'Sturgis H-D', 44.4, -103.5, more: {'phone': '605 555 0100', 'website': 'https://example.com'}));
    await tester.pumpWidget(_host(ctrl, Builder(builder: (c) => TextButton(onPressed: () => DealerSheet.show(c, dealer), child: const Text('pin')))));
    await tester.tap(find.text('pin'));
    await tester.pumpAndSettle();
    expect(find.text('Directions from my location'), findsOneWidget);
    expect(find.text('Call 605 555 0100'), findsOneWidget);
    expect(find.text('Website'), findsOneWidget);
    await tester.tap(find.text('Add to my route'));
    await tester.pumpAndSettle();
    expect(ctrl.isStop(dealer), isTrue);
    expect(find.byType(DealerSheet), findsNothing);
  });

  testWidgets('the ride planner asks for what is missing', (tester) async {
    await tester.pumpWidget(_host(_ctrl([]), const RidePlannerSheet()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show dealers on the way'));
    await tester.pump();
    expect(find.text('Choose where the ride starts.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a chip with a back photo flips when tapped; one without does not', (tester) async {
    ChipItem chip(List<String> urls) => ChipItem.fromApiItem({'id': 1, 'title': 'T', 'images': [for (final u in urls) {'url': u}]});
    await tester.pumpWidget(_host(_ctrl([]), FlipChipImage(chip(['https://x.test/f.jpg', 'https://x.test/b.jpg']))));
    expect(find.text('Front · tap to flip'), findsOneWidget);
    await tester.tap(find.byType(FlipChipImage));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chip-back')), findsOneWidget);
    await tester.tap(find.byType(FlipChipImage));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chip-back')), findsNothing);

    await tester.pumpWidget(_host(_ctrl([]), FlipChipImage(chip(['https://x.test/f.jpg']))));
    expect(find.textContaining('tap to flip'), findsNothing);
  });
}
