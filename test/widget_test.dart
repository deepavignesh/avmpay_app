import 'package:avm_bazaar/demo_brand_logo_assets.dart';
import 'package:avm_bazaar/demo_catalog.dart';
import 'package:avm_bazaar/demo_catalog_names.dart';
import 'package:avm_bazaar/main.dart';
import 'package:avm_bazaar/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Buying opens only once the wallet is connected.
Future<void> connectThenReview(WidgetTester tester) async {
  final review = find.widgetWithText(FilledButton, 'Review purchase');
  expect(tester.widget<FilledButton>(review).onPressed, isNull);
  expect(find.text('Connect your wallet to buy.'), findsOneWidget);
  await tester.tap(find.widgetWithText(OutlinedButton, 'Connect wallet').first);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Connect wallet'));
  await tester.pumpAndSettle();
  expect(tester.widget<FilledButton>(review).onPressed, isNotNull);
  await tester.ensureVisible(review);
  await tester.tap(review);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Marketplace waits for the Android viewport on cold start', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await loader.load();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size.zero;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const AvmBazaar());
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(411, 914);
    await tester.pumpAndSettle();
    expect(find.text('Buy a voucher'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Demo brand artwork is bundled locally', (tester) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets().toSet();
    final missing = [
      for (final card in demoGiftCards)
        if (!demoBrandLogoAssets.containsKey(giftCardKey(card.brand)))
          card.brand,
    ];
    expect(missing, ['Simon']);
    expect(
      demoBrandLogoAssets.values.every(
        (file) => assets.contains('assets/brand-logos/$file'),
      ),
      isTrue,
    );
  });

  test('The supplied catalogue has a card for each distinct label', () {
    final keys = demoGiftCards.map((card) => giftCardKey(card.brand)).toSet();
    expect(keys.length, demoGiftCards.length);
    expect(
      keys.containsAll(
        suppliedDemoNames
            .split('\n')
            .map(giftCardKey)
            .where((key) => key.isNotEmpty),
      ),
      isTrue,
    );
    expect(demoGiftCards.length, 328);
  });

  testWidgets('Search retains separate variants and selects a listed amount', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 950);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await loader.load();
    await tester.pumpWidget(const AvmBazaar());
    await tester.pumpAndSettle();

    final search = find.byType(TextField);
    await tester.enterText(search, 'tanishq gold');
    await tester.pumpAndSettle();
    expect(find.text('Tanishq Gold Coin'), findsOneWidget);
    expect(find.text('Tanishq Gold Jewellery'), findsOneWidget);
    expect(find.text('Tanishq Diamond'), findsNothing);
    await tester.enterText(search, 'shemaroo quarterly 299');
    await tester.pumpAndSettle();
    await tester.tap(find.text('ShemarooMe-Premium Lite Quarterly Rs 299'));
    await tester.pumpAndSettle();
    expect(find.text('₹299'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Domino’s purchase keeps its brand in vouchers and activity', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 950);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await loader.load();
    await tester.pumpWidget(const AvmBazaar());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Domino’s'));
    await tester.pumpAndSettle();
    final amount = find.text('₹100').first;
    await tester.ensureVisible(amount);
    await tester.tap(amount);
    await tester.pumpAndSettle();
    await connectThenReview(tester);
    expect(find.textContaining('₹100 Domino’s gift voucher'), findsOneWidget);
    await tester.tap(find.text('Confirm payment'));
    await tester.pumpAndSettle();
    expect(find.text('Your Domino’s voucher'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('My vouchers'));
    await tester.pumpAndSettle();
    expect(find.text('₹100 Domino’s voucher'), findsOneWidget);
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(find.text('₹100 Domino’s voucher'), findsOneWidget);
    final restored = Store();
    addTearDown(restored.close);
    await restored.init();
    expect(restored.orders.single['product'], 'dominos');
    expect(restored.orders.single['brand'], 'Domino’s');
    expect(restored.balance, 995960000);
  });

  for (final width in [360.0, 1200.0]) {
    testWidgets('Complete a purchase at width $width', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 950);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final loader = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/Inter.ttf'));
      await loader.load();
      await tester.pumpWidget(const AvmBazaar());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('₹500').first);
      await tester.tap(find.text('₹500').first);
      await tester.pumpAndSettle();
      expect(find.text('20.20 AVM'), findsOneWidget);
      await connectThenReview(tester);
      await tester.tap(find.text('Confirm payment'));
      await tester.pumpAndSettle();
      expect(find.text('Your Amazon voucher'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My vouchers'));
      await tester.pumpAndSettle();
      expect(find.text('₹500 Amazon voucher'), findsOneWidget);
      final recovered = Store();
      await recovered.init();
      expect(recovered.orders.length, 1);
      expect(recovered.balance, 979800000);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Demo checkout explains an insufficient balance before payment', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'demo.v1': '{"connected":true,"balance":10000000,"orders":[]}',
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 950);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const AvmBazaar());
    await tester.pumpAndSettle();
    final review = find.text('Review purchase');
    expect(
      tester
          .widget<FilledButton>(
            find.ancestor(of: review, matching: find.byType(FilledButton)),
          )
          .onPressed,
      isNull,
    );
    expect(
      find.text('Your wallet needs 30.40 more AVM for this voucher.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('Order details show the AVM unit', () {
    final details = orderDetails({
      'id': 'a',
      'value': 1000,
      'status': 'issued',
      'units': 40400000,
    });
    expect(details['AVM paid'], '40.40 AVM');
  });
}
