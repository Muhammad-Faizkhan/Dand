import 'dart:convert';

import 'package:dandcollection/controllers/app_controller.dart';
import 'package:dandcollection/controllers/auth_controller.dart';
import 'package:dandcollection/controllers/collections_controller.dart';
import 'package:dandcollection/controllers/user_controller.dart';
import 'package:dandcollection/core/api/api_client.dart';
import 'package:dandcollection/core/api/auth_api.dart';
import 'package:dandcollection/core/api/token_store.dart';
import 'package:dandcollection/core/routes/app_routes.dart';
import 'package:dandcollection/core/routes/route_generator.dart';
import 'package:dandcollection/core/theme/app_theme.dart';
import 'package:dandcollection/main.dart';
import 'package:dandcollection/models/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

/// Report and block: required by App Store Guideline 1.2 and Google Play's
/// User Generated Content policy.

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

const _me = 7;
const _tom = 12;

class _Server {
  final requests = <http.Request>[];
  var blocked = <Map<String, Object?>>[
    {
      'user': {'id': 31, 'username': 'spammer', 'fullName': 'Spam Bot', 'avatarUrl': null},
      'blockedAt': '2026-12-01T10:00:00.000Z',
    },
  ];
  var blockedByMe = false;

  ApiClient client() => ApiClient(
    // Signed in, so requests carry an Authorization header.
    tokens: MemoryTokenStore()..save('access', 'refresh'),
    baseUrl: 'https://api.test',
    httpClient: MockClient((req) async {
      requests.add(req);
      final path = req.url.path;
      if (path == '/api/users/me') return _json({'id': _me, 'email': 'a@b.c', 'username': 'me'});
      if (path == '/api/users/$_tom') {
        return _json({'id': _tom, 'username': 'tom', 'fullName': 'Tom', 'stats': {}, 'blockedByMe': blockedByMe});
      }
      if (path == '/api/items') return _json({'items': [], 'total': 0, 'page': 1, 'pageSize': 100});
      if (path == '/api/reports' && req.method == 'POST') return _json({'id': 1}, 201);
      if (path == '/api/blocks' && req.method == 'GET') return _json(blocked);
      if (path.startsWith('/api/blocks/') && req.method == 'POST') return _json({'blocked': true}, 201);
      if (path.startsWith('/api/blocks/') && req.method == 'DELETE') return http.Response('', 204);
      if (path == '/api/messages/conversations') return _json([]);
      return _json([]);
    }),
  );

  Iterable<String> get calls => requests.map((r) => '${r.method} ${r.url.path}');

  Map<String, dynamic> bodyOf(String method, String path) => jsonDecode(
    requests.lastWhere((r) => r.method == method && r.url.path == path).body,
  ) as Map<String, dynamic>;
}

Future<void> _pump(WidgetTester tester, _Server server, {required String route, Object? arguments}) async {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  final client = server.client();
  final user = UserController(client: client);
  await user.load();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: user),
        ChangeNotifierProvider(create: (_) => CollectionsController(client: client)),
        ChangeNotifierProvider(create: (_) => NavController()),
        ChangeNotifierProvider(create: (_) => WishlistController()),
        ChangeNotifierProvider(create: (_) => TradeController()),
        ChangeNotifierProvider(create: (_) => ChatController(client: client)),
      ],
      child: ResponsiveScreenUtil(
        builder: (context, child) => MaterialApp(
          theme: AppTheme.dark,
          onGenerateRoute: RouteGenerator.generate,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const Key('open'),
                  onPressed: () => Navigator.pushNamed(context, route, arguments: arguments),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
}

ChipItem _tomsChip() => ChipItem.fromApiItem({
  'id': 55,
  'ownerId': _tom,
  'title': 'Bristol \$5',
  'status': 'HAVE',
  'images': [],
  'owner': {'username': 'tom'},
});

void main() {
  testWidgets("someone else's chip can be reported with a reason", (tester) async {
    final server = _Server();
    await _pump(tester, server, route: AppRoutes.itemDetail, arguments: _tomsChip());

    final report = find.byKey(const Key('item-report'));
    await tester.ensureVisible(report);
    await tester.tap(report);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('report-reason-scam')));
    await tester.pump();
    final submit = find.byKey(const Key('report-submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(server.calls, contains('POST /api/reports'));
    expect(server.bodyOf('POST', '/api/reports'), {'targetType': 'ITEM', 'targetId': 55, 'reason': 'SCAM'});
    expect(server.calls.where((c) => c.startsWith('POST /api/blocks')), isEmpty);
  });

  testWidgets('a report needs a reason before it is sent', (tester) async {
    final server = _Server();
    await _pump(tester, server, route: AppRoutes.itemDetail, arguments: _tomsChip());

    final report = find.byKey(const Key('item-report'));
    await tester.ensureVisible(report);
    await tester.tap(report);
    await tester.pumpAndSettle();
    final submit = find.byKey(const Key('report-submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();

    expect(server.calls, isNot(contains('POST /api/reports')));
    expect(find.text('Choose a reason first.'), findsOneWidget);
  });

  testWidgets('your own chip has no report link', (tester) async {
    final server = _Server();
    final mine = ChipItem.fromApiItem({'id': 56, 'ownerId': _me, 'title': 'Mine', 'status': 'HAVE', 'images': []});
    await _pump(tester, server, route: AppRoutes.itemDetail, arguments: mine);
    expect(find.byKey(const Key('item-report')), findsNothing);
  });

  testWidgets('a collector can be blocked from their profile, after confirming', (tester) async {
    final server = _Server();
    await _pump(tester, server, route: AppRoutes.sellerProfile, arguments: (id: _tom, name: 'Tom'));

    await tester.tap(find.byKey(const Key('profile-safety-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('safety-block-user')));
    await tester.pumpAndSettle();
    expect(server.calls, isNot(contains('POST /api/blocks/$_tom')));

    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();

    expect(server.calls, contains('POST /api/blocks/$_tom'));
    expect(find.byKey(const Key('profile-unblock')), findsOneWidget);
    expect(find.text('Message'), findsNothing);
  });

  testWidgets('a blocked collector shows Unblock instead of Message', (tester) async {
    final server = _Server()..blockedByMe = true;
    await _pump(tester, server, route: AppRoutes.sellerProfile, arguments: (id: _tom, name: 'Tom'));

    expect(find.byKey(const Key('profile-unblock')), findsOneWidget);
    // The profile is loaded signed in, so the server can apply blocks.
    final profileRequest = server.requests.firstWhere((r) => r.url.path == '/api/users/$_tom');
    expect(profileRequest.headers['Authorization'], isNotNull);
  });

  testWidgets('Blocked Users lists blocked collectors and unblocks them', (tester) async {
    final server = _Server();
    await _pump(tester, server, route: AppRoutes.blockedUsers);

    expect(find.text('Spam Bot'), findsOneWidget);
    await tester.tap(find.byKey(const Key('unblock-31')));
    await tester.pumpAndSettle();

    expect(server.calls, contains('DELETE /api/blocks/31'));
    expect(find.text('Spam Bot'), findsNothing);
    expect(find.text('You haven’t blocked anyone.'), findsOneWidget);
  });

  test('sign-up waits for the Terms of Use, then sends acceptedTerms', () async {
    final requests = <http.Request>[];
    final client = ApiClient(
      tokens: MemoryTokenStore(),
      baseUrl: 'https://api.test',
      httpClient: MockClient((req) async {
        requests.add(req);
        return _json({'accessToken': 'a', 'refreshToken': 'r'}, 201);
      }),
    );
    final auth = AuthController(api: AuthApi(client));
    addTearDown(auth.dispose);
    auth.emailCtrl.text = 'rider@example.com';
    auth.passwordCtrl.text = 'password123';
    auth.confirmCtrl.text = 'password123';

    expect(await auth.register(), isFalse);
    expect(auth.error, contains('Terms of Use'));
    expect(requests, isEmpty);

    auth.setTermsAccepted(true);
    expect(await auth.register(), isTrue);
    expect((jsonDecode(requests.single.body) as Map)['acceptedTerms'], isTrue);
  });
}
