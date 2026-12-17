// Run with: flutter test --dart-define=LIVE_AVM=true test/live_catalogue_test.dart
import 'package:avm_bazaar/main.dart';
import 'package:avm_bazaar/store.dart';
import 'package:avm_bazaar/wallet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Only Cloudinary images are loaded', () {
    const good = 'https://res.cloudinary.com/demo/image/upload/v1/a.png';
    expect(productImage({'image': good}), good);
    expect(productImage({'image': 'https://evil.example/a.png'}), '');
    expect(productImage({}), '');
  });

  testWidgets('Live products show images and can be searched', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await loader.load();
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(411, 1600);
    addTearDown(tester.view.reset);
    Json product(String id, String region, String image) => {
      'id': id,
      'region': region,
      'country': 'IN',
      'terms': 'T',
      'validity': '',
      'redemptionInstructions': '',
      'values': <int>[],
      'listedValues': [100, 250],
      'reason': 'Unavailable',
      'image': image,
    };
    const image = 'https://res.cloudinary.com/demo/image/upload/v1/a.png';
    final client = MockClient(
      (request) async => request.url.path.endsWith('pricing')
          ? http.Response(
              jsonEncode({
                'rate': 2500,
                'feeBps': 100,
                'walletSignIn': false,
                'network': null,
                'walletNetwork': null,
                'products': [
                  product('amazon-in', 'Amazon India', image),
                  product('f' * 32, 'Flipkart', ''),
                ],
              }),
              200,
            )
          : http.Response(
              jsonEncode({
                'error': {'code': 'unauthenticated', 'message': 'Sign in.'},
              }),
              401,
            ),
    );
    await http.runWithClient(() async {
      await tester.pumpWidget(const AvmBazaar());
      await tester.pumpAndSettle();
    }, () => client);
    expect(find.byTooltip('Amazon India'), findsOneWidget);
    expect(find.byTooltip('Flipkart'), findsOneWidget);
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .where(
            (widget) =>
                widget.image is NetworkImage &&
                (widget.image as NetworkImage).url == image,
          ),
      isNotEmpty,
    );
    await tester.enterText(find.byType(TextField).first, 'flip');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Amazon India'), findsNothing);
    await tester.tap(find.byTooltip('Flipkart'));
    await tester.pumpAndSettle();
    expect(find.text('Flipkart'), findsWidgets);
    // The buy bar stays when nothing can be bought, says why and cannot be tapped.
    final buy = find.widgetWithText(FilledButton, 'Buy now');
    expect(buy, findsOneWidget);
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
    expect(find.text('Unavailable'), findsWidgets);
    expect(tester.takeException(), isNull);
  }, skip: !live);

  test('Limits explain why a value cannot be bought', () {
    final store = Store()
      ..minOrder = 100
      ..maxOrder = 1000
      ..dailyLimit = 5000
      ..monthlyLimit = 25000
      ..available = [50, 100, 500, 1000, 2000];
    expect(store.limitReason(50), contains('minimum purchase is ₹100'));
    expect(store.limitReason(2000), contains('maximum purchase is ₹1,000'));
    expect([100, 1000].every(store.canBuy), isTrue);
    expect(store.limits['Daily limit'], '₹5,000');
    store.dailyLeft = 500;
    expect(store.canBuy(500), isTrue);
    expect(store.limitReason(1000), contains('up to ₹500 more today'));
    store.dailyLeft = 0;
    expect(store.limitReason(100), contains('try again tomorrow'));
    store
      ..dailyLeft = null
      ..monthlyLeft = 100;
    expect(store.limitReason(500), contains('up to ₹100 more this month'));
    store
      ..minOrder = 0
      ..maxOrder = 0
      ..dailyLimit = 0
      ..monthlyLimit = 0
      ..monthlyLeft = null;
    expect(store.canBuy(2000), isTrue);
    expect(store.limits, isEmpty);
    store.close();
  });

  test('Only a wallet that is ready on AVM can buy', () {
    final store = Store()
      ..connected = true
      ..address = '0x1'
      ..balance = 1000000000;
    expect(store.walletReason(100, WalletLink.ready), isEmpty);
    expect(store.walletReason(100, WalletLink.none), contains('Reconnect'));
    expect(
      store.walletReason(100, WalletLink.otherNetwork),
      contains('Switch to AVM'),
    );
    expect(store.walletReason(100, WalletLink.checking), isNotEmpty);
    store.balance = 1;
    expect(store.walletReason(100, WalletLink.ready), contains('more AVM'));
    store.connected = false;
    expect(
      store.walletReason(100, WalletLink.ready),
      contains('could not be read'),
    );
    store.address = '';
    expect(store.walletReason(100, WalletLink.ready), contains('Connect'));
    store.close();
    for (final id in [4567, '4567', '0x11d7', 'eip155:4567']) {
      expect(chainNumber(id), 4567);
    }
    expect(chainNumber(null), isNull);
    expect(chainNumber('avm'), isNull);
  });

  test('Older orders load in pages and survive a refresh', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final all = [
      for (var i = 70; i > 0; i--)
        {'id': 'o$i', 'status': i == 3 ? 'completed' : 'expired', 'created': i},
    ];
    Json pageFrom(int start) => {
      'orders': all.skip(start).take(30).toList(),
      'more': all.length > start + 30,
    };
    final client = MockClient((request) async {
      final sent = jsonDecode(request.body);
      final body = switch (request.url.pathSegments.last) {
        'profile' => {'uid': 'customer'},
        'dashboard' => {
          'connected': false,
          'walletUnavailable': false,
          'balance': '0',
          'address': '',
          ...pageFrom(0),
        },
        'olderOrders' => pageFrom(
          all.indexWhere((order) => order['id'] == sent['after']) + 1,
        ),
        _ => {
          'rate': 2500,
          'feeBps': 100,
          'walletSignIn': false,
          'products': <Json>[],
        },
      };
      return http.Response(jsonEncode(body), 200);
    });
    await http.runWithClient(() async {
      final store = Store();
      await store.init();
      expect(store.orders.length, 30);
      await store.loadMore();
      expect(store.orders.length, 60);
      // A new order arrives. The older ones stay, without repeats.
      all.insert(0, {'id': 'new', 'status': 'expired', 'created': 71});
      await store.refresh();
      expect(store.orders.length, 61);
      expect(store.orders.map((order) => order['id']).toSet().length, 61);
      expect(store.more, isTrue);
      await store.loadMore();
      expect(store.orders.length, 71);
      expect(store.more, isFalse);
      await store.refresh();
      expect(store.orders.length, 71);
      expect(store.more, isFalse);
      store.close();
      // With a filter on, loading goes on until an order matches it.
      final filtered = Store();
      await filtered.init();
      await filtered.loadMore(issuedVoucher);
      expect(filtered.orders.any(issuedVoucher), isTrue);
      filtered.close();
    }, () => client);
  }, skip: !live);

  testWidgets('A signed-in customer sees and cannot pass the limits', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await loader.load();
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 2000);
    addTearDown(tester.view.reset);
    // No fingerprint reader here.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/local_auth'),
      (_) async => false,
    );
    var rate = 2500, linked = false, balance = '900000000';
    final client = MockClient((request) async {
      final body = switch (request.url.pathSegments.last) {
        'profile' => {'uid': 'customer'},
        'dashboard' => {
          'connected': linked,
          'more': false,
          'walletUnavailable': false,
          'balance': balance,
          'address': linked ? '0x${'1' * 40}' : '',
          'mode': linked ? 'injected' : '',
          'orders': [],
          'dailyLeft': 500,
          'monthlyLeft': 20500,
        },
        _ => {
          'rate': rate,
          'feeBps': 100,
          'walletSignIn': false,
          'network': null,
          'walletNetwork': null,
          'min': 100,
          'max': 1000,
          'dailyLimit': 5000,
          'monthlyLimit': 25000,
          'products': [
            {
              'id': 'amazon-in',
              'region': 'Amazon India',
              'country': 'IN',
              'terms': 'T',
              'validity': '',
              'redemptionInstructions': '',
              'values': [500, 1000],
              'listedValues': [500, 1000, 2000],
              'reason': '',
              'image': '',
            },
          ],
        },
      };
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const AvmBazaar());
      await tester.pumpAndSettle();
    }, () => client);
    expect(find.text('₹100 to ₹1,000'), findsOneWidget);
    // An admin change appears without reopening the app.
    expect(find.textContaining('1 AVM = ₹25'), findsOneWidget);
    rate = 3000;
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 AVM = ₹30'), findsOneWidget);
    expect(find.text('₹500 left of ₹5,000'), findsOneWidget);
    expect(find.text('₹20,500 left of ₹25,000'), findsOneWidget);
    expect(find.textContaining('up to ₹500 more today'), findsOneWidget);
    expect(find.textContaining('maximum purchase is ₹1,000'), findsOneWidget);
    final review = find.widgetWithText(FilledButton, 'Review purchase');
    // The voucher is on sale, but buying waits for the wallet.
    expect(tester.widget<FilledButton>(review).onPressed, isNull);
    expect(find.text('Connect your wallet to buy.'), findsWidgets);
    expect(
      find.widgetWithText(OutlinedButton, 'Connect wallet'),
      findsOneWidget,
    );
    linked = true;
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(review).onPressed, isNotNull);
    expect(find.text('Connect your wallet to buy.'), findsNothing);
    balance = '1000000';
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(review).onPressed, isNull);
    expect(find.textContaining('more AVM for this voucher'), findsWidgets);
    // Tapping a blocked value does not select it.
    for (final blocked in ['₹1,000', '₹2,000']) {
      await tester.tap(find.text(blocked).first);
      await tester.pumpAndSettle();
    }
    expect(find.text('₹500'), findsNWidgets(2)); // the tile and the summary
    expect(tester.takeException(), isNull);
  }, skip: !live);

  testWidgets('A customer adds AVM to the balance and buys from it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await loader.load();
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 2000);
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/local_auth'),
      (_) async => false,
    );
    const deposit = '0x2222222222222222222222222222222222222222';
    final network = {
      'id': '0x11d7',
      'name': 'AVM',
      'symbol': 'AVM',
      'decimals': 18,
      'rpcUrl': 'https://rpc.invalid/',
      'minConfirmations': 6,
    };
    final calls = <(String, Json)>[];
    final orders = <Json>[];
    var units = 0, linked = true, dropped = false;
    final entries = <Json>[];
    final client = MockClient((request) async {
      final name = request.url.pathSegments.last;
      final sent = object(jsonDecode(request.body));
      calls.add((name, sent));
      final wallet = {'address': deposit, 'units': units, 'incoming': 0};
      final body = switch (name) {
        'profile' => {'uid': 'customer'},
        'dashboard' => {
          'connected': linked,
          'more': false,
          'walletUnavailable': false,
          'balance': '900000000',
          'address': linked ? '0x${'1' * 40}' : '',
          'mode': linked ? 'injected' : '',
          'orders': orders,
          'dailyLeft': null,
          'monthlyLeft': null,
          'deposit': wallet,
        },
        'depositWallet' => {...wallet, 'minUnits': 1000000, 'entries': entries},
        'depositTransaction' => {
          'chainId': '0x11d7',
          'transaction': {
            'from': '0x${'1' * 40}',
            'to': deposit,
            'value': '0x1',
            'data': '0x',
          },
        },
        'quote' => () {
          orders.insert(0, {
            'id': sent['request'],
            'value': 500,
            'units': 20200000,
            'fee': 500,
            'status': 'order_created',
            'walletMode': 'balance',
            'sender': deposit,
            if (sent['payWith'] == 'wallet') 'fundFrom': '0x${'1' * 40}',
            'region': 'Amazon India',
            'created': DateTime.now().millisecondsSinceEpoch,
            'expires': DateTime.now().millisecondsSinceEpoch + 600000,
          });
          return orders.first;
        }(),
        'order' => orders.first,
        'orderTransaction' => {
          'chainId': '0x11d7',
          'transaction': {
            'from': '0x${'1' * 40}',
            'to': deposit,
            'value': '0x1',
            'data': '0x',
          },
        },
        'paymentLink' => () {
          orders.first.addAll({
            'status': 'voucher_issued',
            'paidAt': 1765870000000,
            'issuedAt': 1765870002000,
          });
          return <String, dynamic>{'paid': true};
        }(),
        'reveal' => {'code': 'GIFT-CODE-0001'},
        'balanceHistory' => {
          'balance': wallet,
          'totals': {'deposited': 41200000, 'spent': 20200000, 'refunded': 0},
          'page': {'page': 1, 'size': 20, 'total': 3},
          'entries': [
            for (final (id, type, amount, after) in [
              ('c', 'deposit', 1000000, 21000000),
              ('b', 'purchase', 20200000, 20000000),
              ('a', 'deposit', 40200000, 40200000),
            ])
              {
                'id': id,
                'type': type,
                'units': amount,
                'after': after,
                'created': 1797421529802,
              },
          ],
        },
        'disconnectWallet' => () {
          linked = false;
          return <String, dynamic>{};
        }(),
        _ => {
          'rate': 2500,
          'feeBps': 100,
          'walletSignIn': false,
          'deposits': true,
          'network': network,
          'walletNetwork': network,
          'min': 100,
          'max': 1000,
          'products': [
            {
              'id': 'amazon-in',
              'region': 'Amazon India',
              'country': 'IN',
              'terms': 'T',
              'validity': '',
              'redemptionInstructions': '',
              'values': [500],
              'listedValues': [500],
              'reason': '',
              'image': '',
            },
          ],
        },
      };
      // The payment is made, but its answer is lost on the way back.
      if (name == 'paymentLink' && !dropped) {
        dropped = true;
        throw http.ClientException('Connection closed');
      }
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    await http.runWithClient(() async {
      await tester.pumpWidget(const AvmBazaar());
      await tester.pumpAndSettle();
    }, () => client);
    final review = find.widgetWithText(FilledButton, 'Review purchase');
    // Buying is always possible here: the wallet is chosen next.
    expect(tester.widget<FilledButton>(review).onPressed, isNotNull);
    // shot:summary
    await tester.tap(find.text('Buy now'));
    await settle();
    expect(find.text('Choose wallet'), findsOneWidget);
    expect(find.text('You need 20.20 AVM more.'), findsOneWidget);
    expect(find.text('900 AVM'), findsWidgets);
    expect(find.text('Pay with AVM bazaar balance'), findsNothing);
    expect(find.text('Disconnect'), findsOneWidget);
    // shot:choose

    // SafePal buys the voucher directly, with one approval of the exact price.
    await tester.tap(find.text('Pay with SafePal'));
    await settle();
    expect(
      calls.lastWhere((call) => call.$1 == 'quote').$2['payWith'],
      'wallet',
    );
    expect(find.text('Paying from'), findsOneWidget);
    expect(find.text('0x1111…1111'), findsWidgets);
    expect(calls.any((call) => call.$1 == 'orderTransaction'), isFalse);
    // shot:review_safepal
    await tester.tap(find.text('Pay 20.20 AVM'));
    await settle();
    expect(calls.where((call) => call.$1 == 'orderTransaction').length, 1);
    // There is no wallet app in a test, so it reports that nothing was confirmed.
    expect(find.textContaining('did not confirm the transfer'), findsWidgets);
    // shot:notice
    await tester.tap(find.text('OK'));
    await settle();
    expect(calls.any((call) => call.$1 == 'paymentLink'), isFalse);
    orders.clear();
    await tester.tap(find.text('Marketplace'));
    await settle();

    // By QR code, then straight on to the purchase once enough has arrived.
    await tester.tap(review);
    await settle();
    await tester.tap(find.text('Add by QR code'));
    await settle();
    expect(find.text(deposit), findsOneWidget);
    expect(find.textContaining('send about 21 AVM'), findsOneWidget);
    expect(find.text('Buy voucher'), findsNothing);
    units = 21000000;
    entries.add({
      'id': 'a',
      'type': 'deposit',
      'units': units,
      'created': 2000,
      'order': '',
    });
    await tester.pump(const Duration(seconds: 10));
    await settle();
    // shot:arrived
    await tester.tap(find.text('Buy voucher'));
    await settle();
    expect(
      calls.lastWhere((call) => call.$1 == 'quote').$2['payWith'],
      'balance',
    );
    expect(calls.any((call) => call.$1 == 'paymentLink'), isFalse);
    expect(find.text('0.80 AVM'), findsOneWidget, reason: 'left after paying');
    // shot:review
    await tester.tap(find.text('Pay 20.20 AVM'));
    await settle();
    expect(calls.where((call) => call.$1 == 'paymentLink').length, 1);
    expect(find.text('Payment successful'), findsOneWidget);
    // shot:success
    await tester.tap(find.text('View code').last);
    await settle();
    expect(find.textContaining('GIFT-CODE-0001'), findsWidgets);
    // shot:code
    Navigator.of(tester.element(find.textContaining('GIFT-CODE-0001').first))
        .pop();
    await settle();

    // With enough in the AVM bazaar balance, either can pay.
    await tester.tap(find.text('Marketplace'));
    await settle();
    await tester.tap(find.text('Buy now'));
    await settle();
    expect(find.text('Pay with AVM bazaar balance'), findsOneWidget);
    expect(find.text('Pay with SafePal'), findsOneWidget);
    // shot:enough
    // Disconnecting keeps the customer on the choice of wallet.
    await tester.tap(find.text('Disconnect'));
    await settle();
    expect(calls.where((call) => call.$1 == 'disconnectWallet').length, 1);
    expect(find.text('Choose wallet'), findsOneWidget);
    expect(find.text('Disconnect'), findsNothing);
    expect(find.text('Connect wallet'), findsOneWidget);
    await tester.tap(find.text('Pay with AVM bazaar balance'));
    await settle();
    expect(calls.where((call) => call.$1 == 'quote').length, 3);
    await tester.tap(find.text('Not now'));
    await settle();
    expect(find.textContaining('Not paid yet. You can pay in'), findsOneWidget);
    expect(calls.where((call) => call.$1 == 'paymentLink').length, 1);

    // The wallet button shows both wallets too.
    await tester.tap(find.widgetWithText(OutlinedButton, '21 AVM'));
    await settle();
    expect(find.text('Your wallets'), findsOneWidget);
    expect(find.text('Add from SafePal'), findsOneWidget);
    expect(find.text('Add by QR code'), findsOneWidget);
    // shot:hub
    await tester.tap(find.text('View balance history'));
    await settle();
    expect(find.text('Voucher bought'), findsOneWidget);
    expect(calls.last.$2['page'], 1);
    // shot:table
    await tester.pageBack();
    await settle();
    await tester.tap(find.text('Activity').last);
    await settle();
    expect(find.text('History'), findsOneWidget);
    // shot:activity
    expect(tester.takeException(), isNull);
  }, skip: !live);

  testWidgets(
    'Values follow the product and admin changes while sales are closed',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final loader = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/Inter.ttf'));
      await loader.load();
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(411, 2000);
      addTearDown(tester.view.reset);
      var amazon = [100, 500, 1000, 2000];
      var empty = <int>[];
      Json product(String id, String region, List<int> listed) => {
        'id': id,
        'region': region,
        'country': 'IN',
        'terms': 'T',
        'validity': '',
        'redemptionInstructions': '',
        'values': <int>[],
        'listedValues': listed,
        'reason': 'Closed',
        'outOfStock': id == 'amazon-in' ? empty : <int>[],
        'image': '',
      };
      final client = MockClient(
        (request) async => request.url.path.endsWith('pricing')
            ? http.Response(
                jsonEncode({
                  'rate': 2500,
                  'feeBps': 100,
                  'walletSignIn': false,
                  'network': null,
                  'walletNetwork': null,
                  'min': 100,
                  'max': 1000,
                  'dailyLimit': 0,
                  'monthlyLimit': 0,
                  'products': [
                    product('amazon-in', 'Amazon India', amazon),
                    product('f' * 32, 'Flipkart', [200, 300]),
                  ],
                }),
                200,
              )
            : http.Response(
                jsonEncode({
                  'error': {'code': 'unauthenticated', 'message': 'Sign in.'},
                }),
                401,
              ),
      );
      await http.runWithClient(() async {
        await tester.pumpWidget(const AvmBazaar());
        await tester.pumpAndSettle();
      }, () => client);
      // A chosen value shows on its tile and in the summary.
      expect(find.text('₹1,000'), findsNWidgets(2));
      await tester.tap(find.text('₹500'));
      await tester.pumpAndSettle();
      expect(find.text('₹500'), findsNWidgets(2));
      final review = find.widgetWithText(FilledButton, 'Review purchase');
      expect(tester.widget<FilledButton>(review).onPressed, isNull);
      // Over the maximum, so it cannot be chosen.
      await tester.tap(find.text('₹2,000'));
      await tester.pumpAndSettle();
      expect(find.text('₹2,000'), findsOneWidget);
      // Another product brings its own values.
      await tester.tap(find.byTooltip('Flipkart'));
      await tester.pumpAndSettle();
      expect(find.text('₹200'), findsNWidgets(2));
      expect(find.text('₹500'), findsNothing);
      await tester.tap(find.byTooltip('Amazon India'));
      await tester.pumpAndSettle();
      expect(find.text('₹100'), findsNWidgets(2));
      // The admin replaces the values while the app is open.
      amazon = [250, 750];
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('₹250'), findsNWidgets(2));
      expect(find.text('₹750'), findsOneWidget);
      expect(find.text('₹100'), findsNothing);
      // The last ₹250 code is removed from stock, then codes are added again.
      empty = [250];
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Out of stock'), findsOneWidget);
      expect(find.text('₹750'), findsNWidgets(2));
      await tester.tap(find.text('₹250'));
      await tester.pumpAndSettle();
      expect(find.text('₹250'), findsOneWidget);
      empty = [];
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Out of stock'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    skip: !live,
  );
}
