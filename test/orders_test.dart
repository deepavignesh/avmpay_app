import 'package:avm_bazaar/orders.dart';
import 'package:avm_bazaar/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;

void main() {
  final now = DateTime.now().millisecondsSinceEpoch;
  Json order(String status, [Json more = const {}]) => {
    'id': 'a' * 32,
    'value': 100,
    'region': 'Blink It',
    'status': status,
    'created': now,
    'expires': now + 600000,
    'units': 13722827,
    ...more,
  };

  test('Dates show in India time on any phone', () {
    final late = DateTime.utc(2026, 12, 31, 18, 40).millisecondsSinceEpoch;
    expect(dateTime(late), '1 Jan 2027, 12:10 AM IST');
    expect(dateOnly(late), '1 Jan 2027');
    expect(timeOnly(late), '12:10 AM IST');
    expect(dateTime(null), '—');
  });

  test('Orders are grouped and explained in plain words', () {
    for (final status in orderLabels.keys) {
      expect(customerLabels[status], isNotEmpty);
      expect(orderHelp(order(status)), isNotEmpty);
    }
    expect(orderGroup(order('manual_review')), OrderGroup.open);
    expect(orderGroup(order('completed')), OrderGroup.ready);
    expect(orderGroup(order('expired')), OrderGroup.ended);
    expect(payable(order('awaiting_payment')), isTrue);
    expect(payable(order('awaiting_payment', {'expires': now - 1})), isFalse);
    expect(payable(order('payment_detected')), isFalse);
    expect(
      orderHelp(
        order('payment_detected', {'confirmations': 5}),
        confirmations: 12,
      ),
      contains('5 of 12'),
    );
    // Someone who may have paid is told not to pay twice.
    expect(
      orderHelp(order('expired', {'paymentStartedAt': now})),
      contains('do not pay again'),
    );
    expect(canAddHash(order('expired', {'paymentStartedAt': now})), isTrue);
    expect(canAddHash(order('expired')), isFalse);
  });

  testWidgets('Cards fit a small phone with large text', (tester) async {
    await (FontLoader(
      'Inter',
    )..addFont(rootBundle.load('assets/Inter.ttf'))).load();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 4000);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    var codes = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Inter'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                VoucherCard(
                  order: order('voucher_issued', {'issuedAt': now}),
                  logo: const Icon(Icons.redeem),
                  onCode: () => codes++,
                ),
                for (final status in orderLabels.keys) ...[
                  ActivityCard(
                    order: order(status),
                    logo: const Icon(Icons.redeem),
                  ),
                  OrderSteps(order(status), confirmations: 12),
                ],
                const AmountRow('Monthly limit', '₹24,800 left of ₹25,000'),
                const CodeBox(label: 'Voucher code', value: 'ABCD-EFGHIJ-KLMN'),
                const ProcessNote(confirmations: 12),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('View code').first);
    expect(codes, 1);
  });

  testWidgets('A payment is followed until the voucher is ready', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            page = context;
            return const Scaffold();
          },
        ),
      ),
    );
    Map<String, dynamic> order(String status) => {
      'id': 'a',
      'value': 500,
      'units': 71330000,
      'region': 'Amazon India',
      'walletMode': 'balance',
      'fundFrom': '0x1',
      'paymentStartedAt': 1,
      'created': 1765870000000,
      'confirmations': 3,
      'status': status,
    };
    Future<void> tick([int seconds = 3]) async {
      await tester.pump(Duration(seconds: seconds));
      await tester.pump(const Duration(milliseconds: 500));
    }

    var loads = 0;
    final result = showProgress(
      page,
      order('payment_detected'),
      confirmations: 6,
      load: () async => switch (++loads) {
        1 => throw StateError('offline'),
        2 => order('voucher_processing')..['paidAt'] = 1765870100000,
        _ => order('voucher_issued')..['paidAt'] = 1765870100000,
      },
    );
    await tick(0);
    expect(find.text('Confirming your payment'), findsOneWidget);
    expect(find.textContaining('3 of 6 confirmations'), findsWidgets);
    await tick();
    expect(find.text('Confirming your payment'), findsOneWidget);
    for (var i = 0; i < 8 && loads < 2; i++) {
      await tick(0);
    }
    expect(find.text('Paid. Getting your voucher'), findsOneWidget);
    await tick();
    expect(find.text('Payment successful'), findsOneWidget);
    await tick(30);
    expect(loads, 3, reason: 'stops checking once it is ready');
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('View code'));
    await tester.tap(find.text('View code'));
    await tester.pump();
    expect((await result)?['status'], 'voucher_issued');
    expect(orderHelp(order('failed')), contains('in your AVM bazaar balance'));
    expect(payLabel(order('order_created')), 'Pay with SafePal');
  });

  group('Paying from the balance', () {
    late BuildContext page;
    Json fresh([Json more = const {}]) =>
        order('order_created', {'walletMode': 'balance', ...more});
    final done = {'status': 'voucher_issued', 'paidAt': now, 'issuedAt': now};
    Future<void> open(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                page = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
    }

    Future<void> wait(WidgetTester tester, int seconds) async {
      for (var i = 0; i < seconds * 4; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    testWidgets('A lost answer is never shown as a failed payment', (
      tester,
    ) async {
      await open(tester);
      var paid = false, online = true, pays = 0;
      showProgress(
        page,
        fresh(),
        pay: () async {
          pays++;
          paid = true;
          online = false;
          throw ClientException('Connection closed');
        },
        load: () async {
          if (!online) throw ClientException('offline');
          return fresh(paid ? done : const {});
        },
      );
      await tester.pump();
      expect(find.text('Paying…'), findsOneWidget);
      await wait(tester, 1);
      expect(find.textContaining('do not pay again'), findsOneWidget);
      expect(find.text('Payment not completed'), findsNothing);
      online = true;
      await wait(tester, 2);
      expect(find.text('Payment successful'), findsOneWidget);
      await wait(tester, 10);
      expect(pays, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('A refused payment says why and can be tried again', (
      tester,
    ) async {
      await open(tester);
      var stocked = false;
      showProgress(
        page,
        fresh(),
        pay: () async {
          if (!stocked) {
            throw const ApiException(
              'failed-precondition',
              'This voucher is out of stock.',
            );
          }
        },
        load: () async => fresh(stocked ? done : const {}),
      );
      await wait(tester, 1);
      expect(find.text('Payment not completed'), findsOneWidget);
      expect(find.textContaining('out of stock'), findsOneWidget);
      expect(find.textContaining('No AVM was taken'), findsOneWidget);
      stocked = true;
      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await wait(tester, 1);
      expect(find.text('Payment successful'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Without internet it stops and does not claim a result', (
      tester,
    ) async {
      await open(tester);
      var pays = 0;
      showProgress(
        page,
        fresh(),
        pay: () async {
          pays++;
          throw ClientException('offline');
        },
        load: () async => throw ClientException('offline'),
      );
      await wait(tester, 15);
      expect(pays, 5);
      expect(find.text('Payment not completed'), findsOneWidget);
      expect(find.textContaining('could not confirm'), findsOneWidget);
      expect(find.textContaining('No AVM was taken'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Close'));
      await tester.tap(find.text('Close'));
      await wait(tester, 3);
      expect(pays, 5);
    });
  });
}
