import 'dart:convert';
import 'dart:io';

import 'package:dandcollection/controllers/app_controller.dart';
import 'package:dandcollection/core/api/api_client.dart';
import 'package:dandcollection/core/api/token_store.dart';
import 'package:dandcollection/models/models.dart';
import 'package:dandcollection/views/messaging/chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:provider/provider.dart';

class _FakePicker extends ImagePickerPlatform {
  _FakePicker(this.path);

  final String path;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => XFile(path);
}

const _photoFile = 'assets/images/avatar_mike.jpg';
const _photoUrl = 'https://api.test/uploads/a.webp';

void main() {
  late List<String> calls;
  late bool uploadFails;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      final loader = FontLoader('Inter')..addFont(File('assets/fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
      await loader.load();
    }
  });

  setUp(() {
    calls = [];
    uploadFails = false;
    ImagePickerPlatform.instance = _FakePicker(_photoFile);
  });

  ChatController controller() => ChatController(
    client: ApiClient(
      tokens: MemoryTokenStore(),
      baseUrl: 'https://api.test',
      httpClient: MockClient((req) async {
        http.Response json(Object body, [int status = 200]) =>
            http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
        if (req.method == 'POST') calls.add('${req.url.path} ${req.url.path == '/api/uploads' ? '' : req.body}'.trim());
        if (req.url.path == '/api/uploads') {
          return uploadFails ? json({'error': 'no'}, 400) : json({'urls': [_photoUrl]}, 201);
        }
        if (req.method == 'GET') return json(<Object>[]);
        final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
        final message = {'id': calls.length, 'senderId': 0, 'body': body['body'], 'attachmentUrl': body['attachmentUrl']};
        if (req.url.path == '/api/messages/conversations') return json({'conversationId': 7, 'message': message}, 201);
        return json(message, 201);
      }),
    ),
  );

  Future<void> open(WidgetTester tester, {int? conversationId}) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final thread = ChatThread(name: 'Jo', initials: 'J', preview: '', time: '', conversationId: conversationId, userId: 2);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => controller(),
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(home: ChatScreen(user: 'Jo', thread: thread)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    calls.clear();
  }

  Future<void> pick(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('chat-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.photo_library_outlined));
    await tester.pumpAndSettle();
  }

  // Reading the file for the upload is real I/O, which only runs inside runAsync.
  Future<void> send(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(find.byIcon(Icons.send_rounded));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));
  }

  final preview = find.byKey(const Key('chat-photo-preview'));

  testWidgets('a photo is picked, previewed, sent and shown in the chat', (tester) async {
    await open(tester, conversationId: 7);
    await pick(tester);
    expect(preview, findsOneWidget);
    expect(calls, isEmpty, reason: 'nothing leaves the phone before Send');

    await send(tester);
    expect(calls, ['/api/uploads', '/api/messages/conversations/7/messages {"attachmentUrl":"$_photoUrl"}']);
    expect(preview, findsNothing);
    expect(find.byKey(const Key('chat-message-photo')), findsOneWidget);
  });

  testWidgets('the cross drops the photo', (tester) async {
    await open(tester, conversationId: 7);
    await pick(tester);
    await tester.tap(find.byKey(const Key('chat-photo-remove')));
    await tester.pump();
    expect(preview, findsNothing);
  });

  testWidgets('a photo that fails to upload stays ready to send again', (tester) async {
    uploadFails = true;
    await open(tester, conversationId: 7);
    await pick(tester);
    await send(tester);
    expect(calls, ['/api/uploads']);
    expect(preview, findsOneWidget);
    expect(find.text("Message didn't send. Try again."), findsOneWidget);
  });

  testWidgets('the first message of a new chat can carry a photo', (tester) async {
    await open(tester);
    await pick(tester);
    await send(tester);
    expect(calls, [
      '/api/messages/conversations {"userId":2,"body":"Photo"}',
      '/api/uploads',
      '/api/messages/conversations/7/messages {"attachmentUrl":"$_photoUrl"}',
    ]);
    expect(preview, findsNothing);
  });
}
