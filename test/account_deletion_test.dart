import 'dart:convert';

import 'package:dandcollection/controllers/auth_controller.dart';
import 'package:dandcollection/core/api/api_client.dart';
import 'package:dandcollection/core/api/auth_api.dart';
import 'package:dandcollection/core/api/token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Settings -> Delete Account (App Store 5.1.1(v), Google Play account deletion),
/// following dandcollection.com/delete-account.

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  test('needs DELETE typed, then deletes and signs out', () async {
    final tokens = MemoryTokenStore();
    await tokens.save('a', 'r');
    final requests = <http.Request>[];
    final client = ApiClient(
      tokens: tokens,
      baseUrl: 'https://api.test',
      httpClient: MockClient((req) async {
        requests.add(req);
        return _json({'graceDays': 14, 'storeSubscription': 'apple'});
      }),
    );
    final auth = AuthController(api: AuthApi(client));
    addTearDown(auth.dispose);

    expect(await auth.deleteAccount(password: 'secret123', confirm: 'delete'), isFalse);
    expect(auth.error, 'Type DELETE to confirm.');
    expect(requests, isEmpty);

    expect(await auth.deleteAccount(password: 'secret123', confirm: 'DELETE'), isTrue);
    expect(requests.single.url.path, '/api/users/me/delete');
    expect(jsonDecode(requests.single.body), {'password': 'secret123', 'confirm': 'DELETE'});
    expect(auth.storeSubscriptionAfterDelete, 'apple');
    expect(await tokens.accessToken, isNull);
  });

  test('signing in during the 14 days reports the account was kept', () async {
    final client = ApiClient(
      tokens: MemoryTokenStore(),
      baseUrl: 'https://api.test',
      httpClient: MockClient((_) async => _json({'accessToken': 'a', 'refreshToken': 'r', 'accountRestored': true})),
    );
    final auth = AuthController(api: AuthApi(client));
    addTearDown(auth.dispose);
    auth.emailCtrl.text = 'rider@example.com';
    auth.passwordCtrl.text = 'password123';

    expect(await auth.login(), isTrue);
    expect(auth.accountRestored, isTrue);
  });
}
