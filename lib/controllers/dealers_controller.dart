import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../core/api/api_client.dart';
import '../core/utils/route_math.dart';
import '../models/models.dart';

/// A town or address found by [DealersController.searchPlaces].
typedef Place = ({String label, LatLng at});

/// A ride with the open dealers near the straight line between its ends, in riding order.
typedef Ride = ({LatLng start, LatLng end, int miles, List<Dealer> dealers});

/// Dealers for the map, nearest first, from `/api/dealers/nearby`.
class DealersController extends ChangeNotifier {
  DealersController({this.client});

  final ApiClient? client;

  /// Sturgis, SD. Used until the phone's location is known, or if it never is.
  static const fallbackCenter = LatLng(44.4097, -103.5091);

  static const _radiusKm = 160; // about 100 miles

  LatLng center = fallbackCenter;
  bool located = false;
  bool loading = false;
  bool _loaded = false;
  List<Dealer> _dealers = const [];

  /// Open dealers around the user. Closed ones are off the map (an older server still sends them).
  List<Dealer> get dealers => _dealers;

  /// A dealer picked from search, which the map flies to. It may be far outside [dealers].
  Dealer? focus;

  /// Google Maps links take at most this many stops.
  static const maxStops = 9;

  final List<Dealer> _stops = [];

  /// Dealers the user put on their route, in order.
  List<Dealer> get stops => List.unmodifiable(_stops);

  bool _same(Dealer a, Dealer b) => a.id != null ? a.id == b.id : a.name == b.name;
  bool isStop(Dealer d) => _stops.any((s) => _same(s, d));

  void toggleStop(Dealer d) {
    if (isStop(d)) {
      _stops.removeWhere((s) => _same(s, d));
    } else if (_stops.length < maxStops) {
      _stops.add(d);
    }
    notifyListeners();
  }

  /// The planned ride, if any. The map shows its dealers instead of the nearby ones.
  Ride? ride;

  /// Finds the open dealers within [miles] of the way from [start] to [end].
  Future<void> planRide(LatLng start, LatLng end, {required int miles}) async {
    final c = client;
    if (c == null) return;
    final limitKm = miles * 1.609;
    final mid = LatLng((start.latitude + end.latitude) / 2, (start.longitude + end.longitude) / 2);
    final data = await c.get(
      '/api/dealers/nearby',
      query: {'lat': mid.latitude, 'lng': mid.longitude, 'radiusKm': (kmBetween(start, end) / 2 + limitKm + 50).ceil()},
    ) as List<dynamic>;
    final near = [
      for (final json in data.cast<Map<String, dynamic>>())
        if (json['closedAt'] == null)
          (json: json, at: offsetFromLine(LatLng((json['lat'] as num).toDouble(), (json['lng'] as num).toDouble()), start, end)),
    ].where((x) => x.at.off <= limitKm).toList()
      ..sort((a, b) => a.at.along.compareTo(b.at.along));
    ride = (
      start: start,
      end: end,
      miles: miles,
      dealers: [
        // The distance shown is from the start of the ride, not from its middle.
        for (final x in near) Dealer.fromJson({...x.json, 'distanceKm': kmBetween(start, LatLng((x.json['lat'] as num).toDouble(), (x.json['lng'] as num).toDouble()))}),
      ],
    );
    _stops
      ..clear()
      ..addAll(ride!.dealers.take(maxStops));
    focus = null;
    notifyListeners();
  }

  void clearRoute() {
    ride = null;
    _stops.clear();
    notifyListeners();
  }

  /// The route in Google Maps: from the ride's start (or here), through the stops.
  Uri? get routeUri => googleRouteUri(
    origin: ride?.start,
    stops: [for (final d in _stops) LatLng(d.lat, d.lng)],
    destination: ride?.end,
  );

  /// Towns and addresses for the ride planner, from Photon (OpenStreetMap; free, no key).
  Future<List<Place>> searchPlaces(String text) async {
    final uri = Uri.https('photon.komoot.io', '/api/', {'q': text, 'limit': '5', 'lang': 'en', 'lat': '39.8', 'lon': '-98.6'});
    final res = await http.get(uri).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw ApiException(res.statusCode, 'Place search failed');
    final features = (jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>)['features'] as List<dynamic>? ?? const [];
    return [for (final f in features.cast<Map<String, dynamic>>()) placeFromPhoton(f)];
  }

  @visibleForTesting
  static Place placeFromPhoton(Map<String, dynamic> f) {
    final p = f['properties'] as Map<String, dynamic>;
    final at = (f['geometry'] as Map<String, dynamic>)['coordinates'] as List<dynamic>;
    final town = p['city'] ?? p['town'] ?? p['village'];
    final street = [p['housenumber'], p['street']].nonNulls.join(' ');
    final parts = <Object>{?p['name'], if (street.isNotEmpty) street, ?town, ?p['state'], if (p['countrycode'] != 'US') ?p['country']};
    return (label: parts.join(', '), at: LatLng((at[1] as num).toDouble(), (at[0] as num).toDouble()));
  }

  void focusOn(Dealer dealer) {
    focus = dealer;
    notifyListeners();
  }

  /// Open dealers whose name or address has every word of [query], e.g. "sturgis" or "bristol va".
  /// Searches every dealer, not just the nearby ones. Nearest first when the location is known.
  Future<List<Dealer>> search(String query) async {
    final c = client;
    final q = query.trim();
    if (c == null || q.isEmpty) return const [];
    final data = await c.get('/api/dealers', query: {'search': q, 'openOnly': 'true', 'limit': 40}) as List<dynamic>;
    final p = position;
    final found = [
      for (final d in data.cast<Map<String, dynamic>>())
        if (d['closedAt'] == null)
          Dealer.fromJson({
            ...d,
            if (p != null)
              'distanceKm': Geolocator.distanceBetween(p.latitude, p.longitude, (d['lat'] as num).toDouble(), (d['lng'] as num).toDouble()) / 1000,
          }),
    ];
    if (p != null) {
      double km(Dealer d) => Geolocator.distanceBetween(p.latitude, p.longitude, d.lat, d.lng);
      found.sort((a, b) => km(a).compareTo(km(b)));
    }
    return found;
  }

  /// The last fix from the phone, kept for check-ins.
  Position? position;

  static const checkInRadiusM = 50.0;

  /// The closest open dealer the user is standing at, if any (accuracy forgiven up to 25 m, as on the server).
  Dealer? get dealerHere {
    final p = position;
    if (p == null) return null;
    Dealer? best;
    var bestM = double.infinity;
    for (final d in dealers) {
      if (d.closed) continue; // no points at a closed dealership
      final m = Geolocator.distanceBetween(p.latitude, p.longitude, d.lat, d.lng);
      if (m - p.accuracy.clamp(0, 25) <= checkInRadiusM && m < bestM) {
        best = d;
        bestM = m;
      }
    }
    return best;
  }

  /// Takes a fresh fix and reloads the list, e.g. after a check-in or on pull-to-refresh.
  Future<void> refresh() => load(force: true);

  Future<void> load({bool force = false}) async {
    final c = client;
    if (c == null || loading || (_loaded && !force)) return;
    loading = true;
    notifyListeners();
    try {
      final here = await _locate();
      if (here != null) {
        position = here;
        center = LatLng(here.latitude, here.longitude);
        located = true;
      }
      final data = await c.get(
        '/api/dealers/nearby',
        // Signed in, each dealer also says when this user may check in there again.
        // Without a location, list every dealer rather than only those around the fallback.
        query: {'lat': center.latitude, 'lng': center.longitude, 'radiusKm': located ? _radiusKm : 20000},
      ) as List<dynamic>;
      _dealers = [
        for (final d in data.cast<Map<String, dynamic>>())
          if (d['closedAt'] == null) Dealer.fromJson(d),
      ];
      _loaded = true;
    } on ApiException {
      // Keep whatever was shown.
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<Position?> _locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;
      // Check-ins need a fix good to tens of metres.
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
    } catch (_) {
      // Timeouts and platform errors just mean we use the fallback.
      return null;
    }
  }
}
