import 'package:latlong2/latlong.dart';

const _distance = Distance();

double kmBetween(LatLng a, LatLng b) => _distance.as(LengthUnit.Meter, a, b) / 1000;

/// How far [p] is from the straight line [a] -> [b], and how far along it the
/// nearest spot is (km). Flat-earth maths: plenty for "within 50 miles of the ride".
({double off, double along}) offsetFromLine(LatLng p, LatLng a, LatLng b) {
  final mid = LatLng((a.latitude + b.latitude) / 2, a.longitude);
  final k = kmBetween(mid, LatLng(mid.latitude, mid.longitude + 0.1)) / kmBetween(mid, LatLng(mid.latitude + 0.1, mid.longitude));
  final dx = (b.longitude - a.longitude) * k, dy = b.latitude - a.latitude;
  final px = (p.longitude - a.longitude) * k, py = p.latitude - a.latitude;
  final len2 = dx * dx + dy * dy;
  final t = len2 == 0 ? 0.0 : ((px * dx + py * dy) / len2).clamp(0.0, 1.0);
  final near = LatLng(a.latitude + t * dy, a.longitude + t * dx / k);
  return (off: kmBetween(p, near), along: kmBetween(a, near));
}

/// Google Maps driving directions through [stops] in order. Without an [origin]
/// Google starts from the phone's location; without a [destination] the last stop is the end.
Uri? googleRouteUri({LatLng? origin, required List<LatLng> stops, LatLng? destination}) {
  final via = [...stops];
  final end = destination ?? (via.isEmpty ? null : via.removeLast());
  if (end == null) return null;
  String fmt(LatLng c) => '${c.latitude},${c.longitude}';
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'origin': ?(origin == null ? null : fmt(origin)),
    'destination': fmt(end),
    if (via.isNotEmpty) 'waypoints': via.map(fmt).join('|'),
    'travelmode': 'driving',
  });
}
