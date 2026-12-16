import 'dart:async';

import 'package:dandcollection/widgets/busy_tap.dart';
import 'package:dandcollection/widgets/buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget Function(BuildContext context) body) => ScreenUtilInit(
  designSize: const Size(390, 844),
  builder: (_, _) => MaterialApp(
    home: Scaffold(
      body: Center(child: Builder(builder: body)),
    ),
  ),
);

final _spinner = find.byType(CircularProgressIndicator);

void main() {
  for (final (name, build) in <(String, Widget Function(TapAction))>[
    ('PrimaryButton', (tap) => PrimaryButton(label: 'Go', onTap: tap)),
    ('SecondaryButton', (tap) => SecondaryButton(label: 'Go', onTap: tap)),
    ('LoadingTap', (tap) => LoadingTap(onTap: tap, child: const Text('Go'))),
  ]) {
    testWidgets('$name shows a loader until the work ends and ignores more taps', (tester) async {
      var calls = 0;
      final work = Completer<void>();
      await tester.pumpWidget(
        _app(
          (_) => build(() {
            calls++;
            return work.future;
          }),
        ),
      );
      final size = tester.getSize(find.byType(GestureDetector).first);

      await tester.tap(find.text('Go'));
      await tester.pump();
      expect(_spinner, findsOneWidget);
      expect(tester.getSize(find.byType(GestureDetector).first), size, reason: 'the layout must not jump');
      await tester.tap(find.byType(GestureDetector).first, warnIfMissed: false);
      await tester.pump();
      expect(calls, 1, reason: 'a double tap must not send twice');

      work.complete();
      await tester.pumpAndSettle();
      expect(_spinner, findsNothing);
      await tester.tap(find.text('Go'));
      expect(calls, 2);
    });
  }

  testWidgets('the loader goes away when the work fails', (tester) async {
    final work = Completer<void>();
    await tester.pumpWidget(_app((_) => PrimaryButton(label: 'Go', onTap: () => work.future.catchError((_) {}))));
    await tester.tap(find.text('Go'));
    await tester.pump();
    expect(_spinner, findsOneWidget);
    work.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Go'), findsOneWidget);
  });

  testWidgets('no loader behind a dialog; it shows once the dialog is answered', (tester) async {
    final work = Completer<void>();
    await tester.pumpWidget(
      _app(
        (context) => PrimaryButton(
          label: 'Go',
          onTap: () async {
            await showDialog<void>(
              context: context,
              builder: (c) => TextButton(onPressed: () => Navigator.pop(c), child: const Text('Yes')),
            );
            await work.future;
          },
        ),
      ),
    );
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(_spinner, findsNothing);
    await tester.tap(find.text('Yes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_spinner, findsOneWidget);
    work.complete();
    await tester.pumpAndSettle();
    expect(_spinner, findsNothing);
  });

  testWidgets('a button that opened a screen works again after that screen is removed', (tester) async {
    late BuildContext top;
    Route<void> page() => MaterialPageRoute(
      builder: (c) {
        top = c;
        return const Text('page');
      },
    );
    await tester.pumpWidget(
      _app((context) => PrimaryButton(label: 'Go', onTap: () => Navigator.push(context, page()))),
    );
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    unawaited(Navigator.of(top).pushAndRemoveUntil(page(), (r) => r.isFirst));
    await tester.pumpAndSettle();
    Navigator.of(top).pop();
    await tester.pumpAndSettle();

    expect(_spinner, findsNothing);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('runWithLoader covers the screen until the work ends', (tester) async {
    final work = Completer<int>();
    int? result;
    await tester.pumpWidget(
      _app(
        (context) => TextButton(
          onPressed: () async => result = await runWithLoader(context, () => work.future),
          child: const Text('Go'),
        ),
      ),
    );
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_spinner, findsOneWidget);
    work.complete(7);
    await tester.pumpAndSettle();
    expect(result, 7);
    expect(_spinner, findsNothing);
  });
}
