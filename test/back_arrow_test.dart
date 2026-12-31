import 'dart:io';

import 'package:dandcollection/controllers/app_controller.dart';
import 'package:dandcollection/controllers/auth_controller.dart';
import 'package:dandcollection/controllers/collections_controller.dart';
import 'package:dandcollection/controllers/notifications_controller.dart';
import 'package:dandcollection/controllers/rewards_controller.dart';
import 'package:dandcollection/controllers/user_controller.dart';
import 'package:dandcollection/core/routes/app_routes.dart';
import 'package:dandcollection/core/routes/route_generator.dart';
import 'package:dandcollection/core/theme/app_theme.dart';
import 'package:dandcollection/main.dart';
import 'package:dandcollection/widgets/back_arrow.dart';
import 'package:dandcollection/widgets/buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Routes that render without a platform channel. The map needs
/// `path_provider`, which has no implementation under `flutter test`.
final routes = <String>[
  AppRoutes.onboarding,
  AppRoutes.createAccount,
  AppRoutes.verifyEmail,
  AppRoutes.enterCode,
  AppRoutes.forgotPassword,
  AppRoutes.createNewPassword,
  AppRoutes.congratulations,
  AppRoutes.choosePlan,
  AppRoutes.planPayment,
  AppRoutes.subscribed,
  AppRoutes.whatYouCollect,
  AppRoutes.profileCompleted,
  AppRoutes.filters,
  AppRoutes.wishlist,
  AppRoutes.search,
  AppRoutes.notifications,
  AppRoutes.tradeMatches,
  AppRoutes.proposeTrade,
  AppRoutes.addToTrade,
  AppRoutes.reviewConfirm,
  AppRoutes.tradeSent,
  AppRoutes.tradeConfirmed,
  AppRoutes.tradeRejected,
  AppRoutes.itemDetail,
  AppRoutes.shipping,
  AppRoutes.checkout,
  AppRoutes.orderPlaced,
  AppRoutes.trackOrder,
  AppRoutes.auctionDetail,
  AppRoutes.placeBid,
  AppRoutes.bidPlaced,
  AppRoutes.auctionWinner,
  AppRoutes.messages,
  AppRoutes.chat,
  AppRoutes.myProfile,
  AppRoutes.editProfile,
  AppRoutes.sellerProfile,
  AppRoutes.collections,
  AppRoutes.eventDetail,
  AppRoutes.myActivity,
  AppRoutes.addItem,
  AppRoutes.itemForm,
  AppRoutes.createCategory,
  AppRoutes.addToCollection,
  AppRoutes.settings,
  AppRoutes.pushNotifications,
  AppRoutes.tradePreferences,
  AppRoutes.changePassword,
  AppRoutes.privacyPolicy,
  AppRoutes.helpFeedback,
  AppRoutes.thankYouPassword,
  AppRoutes.paymentMethods,
  AppRoutes.addCard,
  AppRoutes.manageCard,
  AppRoutes.orderRequests,
  AppRoutes.confirmRequest,
  AppRoutes.requestSent,
  AppRoutes.orderRejected,
  AppRoutes.ordersPurchase,
  AppRoutes.ordersTrade,
  AppRoutes.tradeCompleted,
  AppRoutes.auctionLost,
  AppRoutes.editCollect,
  AppRoutes.enterOtp,
  AppRoutes.blockedUsers,
  AppRoutes.deleteAccount,
  AppRoutes.terms,
  AppRoutes.wallet,
  AppRoutes.walletHistory,
  AppRoutes.leaderboard,
  AppRoutes.chipStore,
];

/// Pages that lead forward or close with their own buttons, so they have no arrow.
const _noArrow = <String>{
  AppRoutes.onboarding,
  AppRoutes.congratulations,
  AppRoutes.subscribed,
  AppRoutes.whatYouCollect,
  AppRoutes.profileCompleted,
  AppRoutes.search,
  AppRoutes.tradeSent,
  AppRoutes.bidPlaced,
  AppRoutes.thankYouPassword,
  AppRoutes.tradeCompleted,
};

final _navigator = GlobalKey<NavigatorState>();

Widget _app() => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthController()),
      ChangeNotifierProvider(create: (_) => NavController()),
      ChangeNotifierProvider(create: (_) => UserController()),
      ChangeNotifierProvider(create: (_) => MarketplaceController()),
      ChangeNotifierProvider(create: (_) => WishlistController()),
      ChangeNotifierProvider(create: (_) => TradeController()),
      ChangeNotifierProvider(create: (_) => CheckoutController()),
      ChangeNotifierProvider(create: (_) => AuctionController()),
      ChangeNotifierProvider(create: (_) => ChatController()),
      ChangeNotifierProvider(create: (_) => SettingsController()),
      ChangeNotifierProvider(create: (_) => SellController()),
      ChangeNotifierProvider(create: (_) => ProfileController()),
      ChangeNotifierProvider(create: (_) => CollectionsController()),
      ChangeNotifierProvider(create: (_) => NotificationsController()),
      ChangeNotifierProvider(create: (_) => RewardsController()),
    ],
    child: ResponsiveScreenUtil(
      builder: (context, child) => MaterialApp(
        navigatorKey: _navigator,
        theme: AppTheme.dark,
        home: const Scaffold(body: Text('ROOT')),
        onGenerateRoute: RouteGenerator.generate,
      ),
    ),
);

void main() {
  // The real font: the test default is much wider and overflows rows that fit on a phone.
  setUpAll(() async {
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      final loader = FontLoader('Inter')
        ..addFont(File('assets/fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
      await loader.load();
    }
  });

  // Straight on the icon, and where a thumb lands when it misses it.
  const touches = {'centre': Offset.zero, 'up-left': Offset(-20, -20), 'down-right': Offset(20, 20)};

  for (final route in routes) {
    testWidgets('back arrow leaves $route on an iPhone SE', (tester) async {
      tester.view.physicalSize = const Size(375 * 2, 667 * 2);
      tester.view.devicePixelRatio = 2;
      tester.view.padding = const FakeViewPadding(top: 20 * 2);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app());

      for (final touch in touches.entries) {
        _navigator.currentState!.pushNamed(route);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('ROOT'), findsNothing);

        final arrow = find.byType(BackArrow).evaluate().isNotEmpty
            ? find.byType(BackArrow)
            : find.widgetWithIcon(CircleIconButton, Icons.arrow_back);
        if (_noArrow.contains(route)) {
          expect(arrow, findsNothing);
          return;
        }
        expect(arrow, findsOneWidget, reason: '$route has no back arrow');

        // The round buttons are 44 wide already; stay inside the circle's box.
        final offset = find.byType(BackArrow).evaluate().isEmpty ? touch.value * 0.9 : touch.value;
        await tester.tapAt(tester.getCenter(arrow) + offset);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('ROOT'), findsOneWidget, reason: '${touch.key} tap did not go back');
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  }
}
