import 'dart:convert';
import 'dart:io';

import 'package:dandcollection/controllers/app_controller.dart';
import 'package:dandcollection/core/api/api_client.dart';
import 'package:dandcollection/core/api/token_store.dart';
import 'package:dandcollection/models/item_type.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _url = 'https://api.test/uploads/0123456789abcdef0123456789abcdef.jpg';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

final _suggestion = {
  'isChip': true,
  'title': 'Harley-Davidson of Bristol \$5 Chip',
  'dealership': 'Harley-Davidson of Bristol',
  'city': 'Bristol',
  'state': 'CT',
  'year': 2004,
  'denomination': '\$5',
  'colors': ['blue', 'white'],
  'condition': 'Excellent',
  'description': 'Blue and white Bristol dealership chip.',
  'confidence': 'high',
  'unreadable': null,
};

File _photo() {
  final f = File('${Directory.systemTemp.path}/dandc_scan_test.jpg');
  f.writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xD9]);
  return f;
}

const _bristol = {'id': 214, 'name': 'Harley-Davidson of Bristol', 'address': '75 Middle St, Bristol, CT 06010, USA', 'lat': 41.67, 'lng': -72.94};

SellController _sell(
  Future<http.Response> Function(http.Request) items,
  List<http.BaseRequest> seen, {
  List<Map<String, Object>> dealers = const [_bristol],
}) {
  final client = ApiClient(
    tokens: MemoryTokenStore(),
    baseUrl: 'https://api.test',
    httpClient: MockClient((req) async {
      seen.add(req);
      if (req.url.path == '/api/uploads') return _json({'urls': [_url]}, 201);
      if (req.url.path == '/api/items/scan') return _json({'imageUrl': _url, 'suggestion': _suggestion});
      if (req.url.path == '/api/dealers') return _json(dealers);
      return items(req);
    }),
  );
  return SellController(client: client);
}

void main() {
  test('the back is saved after the front, with the item type', () async {
    final seen = <http.BaseRequest>[];
    var n = 0;
    final client = ApiClient(
      tokens: MemoryTokenStore(),
      baseUrl: 'https://api.test',
      httpClient: MockClient((req) async {
        seen.add(req);
        if (req.url.path == '/api/uploads') return _json({'urls': ['https://api.test/${n++}.jpg']}, 201);
        if (req.url.path == '/api/items/scan') return _json({'imageUrl': _url, 'suggestion': _suggestion});
        if (req.url.path == '/api/dealers') return _json([_bristol]);
        return _json({'id': 7}, 201);
      }),
    );
    final sell = SellController(client: client)..setItemType(ItemType.keyRing);

    await sell.scanPhoto(_photo().path, back: _photo().path);
    expect((await sell.save()).status, SaveStatus.saved);

    final create = seen.whereType<http.Request>().singleWhere((r) => r.url.path == '/api/items');
    final body = jsonDecode(create.body) as Map<String, dynamic>;
    expect(body['imageUrls'], ['https://api.test/0.jpg', 'https://api.test/1.jpg']);
    expect(body['itemType'], 'key-ring');
    expect(sell.itemType, ItemType.chip, reason: 'the next item starts as a chip again');
  });

  test('the scan fills the form, and nothing is saved until the user confirms', () async {
    final seen = <http.BaseRequest>[];
    final sell = _sell((req) async => _json({'id': 7}, 201), seen);

    await sell.scanPhoto(_photo().path);

    expect(sell.titleCtrl.text, 'Harley-Davidson of Bristol \$5 Chip');
    expect(sell.dealerCtrl.text, 'Harley-Davidson of Bristol');
    expect(sell.dealer?.id, 214, reason: 'one dealer matches the scanned name, so it is picked');
    final lookup = seen.singleWhere((r) => r.url.path == '/api/dealers');
    expect(lookup.url.queryParameters['search'], 'Harley-Davidson of Bristol');
    expect(sell.yearCtrl.text, '2004');
    expect(sell.condition, 'Near Mint');
    expect(sell.scan!.summary, 'Bristol CT · \$5');
    expect(seen.where((r) => r.url.path == '/api/items'), isEmpty, reason: 'scanning must not create the item');

    final result = await sell.save();

    expect(result.status, SaveStatus.saved);
    final create = seen.whereType<http.Request>().singleWhere((r) => r.url.path == '/api/items');
    final body = jsonDecode(create.body) as Map<String, dynamic>;
    expect(body['title'], 'Harley-Davidson of Bristol', reason: 'a chip is named after its dealership');
    expect(body.containsKey('rarity'), isFalse, reason: 'rarity was removed');
    expect(body['brand'], 'Harley-Davidson of Bristol');
    expect(body['dealerId'], 214);
    expect(body['year'], 2004);
    expect(body['imageUrls'], [_url]);
    expect(body['status'], 'FOR_TRADE');
  });

  test('several matching dealers are left for the user to pick, and none is sent', () async {
    final seen = <http.BaseRequest>[];
    // Neither is named exactly as on the chip, so the app can't tell them apart.
    final east = {..._bristol, 'id': 215, 'name': 'Bristol Harley-Davidson East'};
    final west = {..._bristol, 'id': 216, 'name': 'Bristol Harley-Davidson West'};
    final sell = _sell((req) async => _json({'id': 7}, 201), seen, dealers: [east, west]);

    await sell.scanPhoto(_photo().path);

    expect(sell.dealer, isNull);
    // The second lookup adds the city to narrow it down.
    final searches = seen.where((r) => r.url.path == '/api/dealers').map((r) => r.url.queryParameters['search']);
    expect(searches, ['Harley-Davidson of Bristol', 'Harley-Davidson of Bristol Bristol']);

    await sell.save();
    final create = seen.whereType<http.Request>().singleWhere((r) => r.url.path == '/api/items');
    expect((jsonDecode(create.body) as Map<String, dynamic>).containsKey('dealerId'), isFalse);
  });

  test('a dealer named exactly as on the chip is picked over others in the same town', () async {
    final seen = <http.BaseRequest>[];
    final other = {..._bristol, 'id': 215, 'name': 'Bristol Southside H-D'};
    final sell = _sell((req) async => _json({'id': 7}, 201), seen, dealers: [other, _bristol]);

    await sell.scanPhoto(_photo().path);

    expect(sell.dealer?.id, 214);
    expect(seen.where((r) => r.url.path == '/api/dealers'), hasLength(1));
  });

  test('a dealer lookup that fails never breaks the scan', () async {
    final seen = <http.BaseRequest>[];
    final client = ApiClient(
      tokens: MemoryTokenStore(),
      baseUrl: 'https://api.test',
      httpClient: MockClient((req) async {
        seen.add(req);
        if (req.url.path == '/api/uploads') return _json({'urls': [_url]}, 201);
        if (req.url.path == '/api/items/scan') return _json({'imageUrl': _url, 'suggestion': _suggestion});
        return _json({'error': 'Server error'}, 500);
      }),
    );
    final sell = SellController(client: client);

    await sell.scanPhoto(_photo().path);

    expect(sell.scanError, isNull);
    expect(sell.titleCtrl.text, 'Harley-Davidson of Bristol \$5 Chip');
    expect(sell.dealer, isNull);
  });

  test('hitting the chip limit asks for an upgrade', () async {
    final sell = _sell(
      (req) async => _json({
        'error': 'Upload limit reached for the Free Trial plan (100 items). Upgrade to raise your limit.',
        'details': {'code': 'UPGRADE_REQUIRED', 'reason': 'item_limit'},
      }, 403),
      [],
    );
    await sell.scanPhoto(_photo().path);

    final result = await sell.save();

    expect(result.status, SaveStatus.upgradeRequired);
    expect(result.message, contains('Upload limit'));
  });

  test('a failed scan leaves an empty form for the user to fill in', () async {
    final client = ApiClient(
      tokens: MemoryTokenStore(),
      baseUrl: 'https://api.test',
      httpClient: MockClient((req) async {
        if (req.url.path == '/api/uploads') return _json({'urls': [_url]}, 201);
        return _json({'error': "Couldn't read the chip from that photo. Enter the details by hand."}, 422);
      }),
    );
    final sell = SellController(client: client);

    await sell.scanPhoto(_photo().path);

    expect(sell.scan, isNull);
    expect(sell.scanError, contains("Couldn't read the chip"));
    expect(sell.titleCtrl.text, isEmpty);
    expect(sell.canSave, isFalse, reason: "needs a dealership (the chip's name) before saving");
  });
}
