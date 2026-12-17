import 'package:avm_bazaar/balance_page.dart';
import 'package:avm_bazaar/deposit_sheets.dart';
import 'package:avm_bazaar/orders.dart';
import 'package:avm_bazaar/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter_wc/qr_flutter_wc.dart';

const address = '0x1111111111111111111111111111111111112222';
Json deposit(int units, int incoming, [List<Json> entries = const []]) => {
  'address': address,
  'units': units,
  'incoming': incoming,
  'minUnits': 1000000,
  'entries': entries,
};

void main() {
  late BuildContext page;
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
        home: Builder(
          builder: (context) {
            page = context;
            return const Scaffold();
          },
        ),
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('The deposit screen shows the QR code and a new deposit', (
    tester,
  ) async {
    await open(tester);
    var loads = 0;
    showDeposit(
      page,
      deposit(0, 0),
      network: 'AVM',
      load: () async => switch (++loads) {
        1 => deposit(0, 25000000),
        2 => throw StateError('offline'),
        _ => deposit(25000000, 0, [
          {'type': 'deposit', 'units': 25000000, 'created': 1765870000000},
        ]),
      },
    );
    await settle(tester);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text(address), findsOneWidget);
    expect(find.textContaining('Send only AVM Coin'), findsOneWidget);
    expect(find.textContaining('at least 1 AVM'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.textContaining('25 AVM received'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.textContaining('25 AVM received'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.text('25 AVM'), findsOneWidget);
    expect(find.text('+25 AVM'), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.pop(page);
    await settle(tester);
    await settle(tester);
    final before = loads;
    await tester.pump(const Duration(seconds: 30));
    expect(loads, before, reason: 'closing the screen stops the checks');
  });

  const linked = '0x1111111111111111111111111111111111111111';
  testWidgets('The wallet screens return what the customer taps', (
    tester,
  ) async {
    // In-app balance, linked wallet, what the wallet needs, price, tapped label, result.
    for (final (balance, wallet, step, price, label, choice) in [
      (5000000, '', 'Connect wallet', 0, 'Add from SafePal', HubChoice.safePal),
      (5000000, '', 'Connect wallet', 0, 'Add by QR code', HubChoice.qr),
      (5000000, '', 'Connect wallet', 0, 'Connect wallet', HubChoice.connect),
      (5000000, linked, null, 0, 'Disconnect', HubChoice.disconnect),
      (5000000, linked, null, 0, 'View balance history', HubChoice.history),
      (
        5000000,
        linked,
        null,
        5000000,
        'Pay with AVM bazaar balance',
        HubChoice.balance,
      ),
      (5000000, linked, null, 5000000, 'Pay with SafePal', HubChoice.safePal),
      (5000000, linked, null, 7000000, 'Add by QR code', HubChoice.qr),
      (5000000, linked, null, 7000000, 'Pay with SafePal', HubChoice.safePal),
      (5000000, linked, null, 7000000, 'Disconnect', HubChoice.disconnect),
      (
        5000000,
        linked,
        'Reconnect wallet',
        7000000,
        'Disconnect',
        HubChoice.disconnect,
      ),
    ]) {
      await open(tester);
      final result = showWallets(
        page,
        balance: balance,
        incoming: 0,
        canAdd: true,
        wallet: wallet,
        walletBalance: wallet.isEmpty ? null : 9000000,
        walletStep: step,
        price: price,
        voucher: 'Amazon ₹500',
      );
      await tester.pumpAndSettle();
      expect(find.text('5 AVM'), findsOneWidget);
      expect(
        find.text('Pay with AVM bazaar balance'),
        price > 0 && price <= balance ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('You need 2 AVM more.'),
        price > balance ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Disconnect'),
        wallet.isEmpty ? findsNothing : findsOneWidget,
      );
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(await result, choice);
    }
  });

  testWidgets('AVM sent from a wallet is followed until it arrives', (
    tester,
  ) async {
    await open(tester);
    final old = {'type': 'deposit', 'units': 1000000, 'created': 1000};
    var loads = 0;
    showDeposit(
      page,
      deposit(1000000, 0, [old]),
      network: 'AVM',
      sent: 70000000,
      load: () async => switch (++loads) {
        1 => deposit(1000000, 70000000, [old]),
        _ => deposit(71000000, 0, [
          {'type': 'deposit', 'units': 70000000, 'created': 2000},
          old,
        ]),
      },
    );
    await settle(tester);
    expect(find.text('Adding 70 AVM'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing, reason: 'it was sent');
    expect(find.textContaining('Waiting for the network'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.textContaining('70 AVM received'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.textContaining('You can buy a voucher now'), findsOneWidget);
    expect(find.text('71 AVM'), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.pop(page);
    await settle(tester);
    await settle(tester);
  });

  testWidgets('The amount to add is suggested and checked', (tester) async {
    await open(tester);
    final result = askAmount(
      page,
      walletBalance: 100000000,
      minUnits: 1000000,
      missing: 68620000,
    );
    await tester.pumpAndSettle();
    expect(find.text('70'), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Continue to SafePal');
    bool enabled() => tester.widget<FilledButton>(button).onPressed != null;
    expect(enabled(), isTrue);
    for (final (text, problem) in [
      ('0.5', 'Add at least 1 AVM'),
      ('100', 'Your wallet has 100 AVM'),
      ('1.2.3', 'Enter an amount'),
    ]) {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
      expect(find.textContaining(problem), findsOneWidget);
      expect(enabled(), isFalse);
    }
    await tester.enterText(find.byType(TextField), '12.5');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(await result, 12500000);
  });

  testWidgets('The balance table loads in pages without repeats', (
    tester,
  ) async {
    await open(tester);
    Json row(String id, String type, int units, int after) => {
      'id': id,
      'type': type,
      'units': units,
      'after': after,
      'created': 1765870000000,
    };
    var fail = true;
    Future<Json> load(int number, String type) async {
      if (fail) throw StateError('offline');
      if (type.isNotEmpty) {
        return {
          'balance': {'units': 2857336, 'incoming': 0},
          'totals': {'deposited': 3000000, 'spent': 142664, 'refunded': 0},
          'page': {'page': 1, 'size': 2, 'total': type == 'refund' ? 0 : 1},
          'entries': [
            if (type == 'purchase')
              row('b', 'purchase', 142664, 1857336)..addAll({
                'region': 'Amazon India',
                'value': 1,
                'order': 'ref-1',
              }),
          ],
        };
      }
      return {
        'balance': {'units': 2857336, 'incoming': 500000},
        'totals': {'deposited': 3000000, 'spent': 142664, 'refunded': 0},
        'page': {'page': number, 'size': 2, 'total': 3},
        'entries': number == 1
            ? [
                row('c', 'deposit', 1000000, 2857336),
                row('b', 'purchase', 142664, 1857336),
              ]
            : [
                row('b', 'purchase', 142664, 1857336),
                row('a', 'deposit', 2000000, 2000000),
              ],
      };
    }

    Navigator.push<void>(
      page,
      MaterialPageRoute(builder: (_) => BalancePage(load: load)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not load'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not load'), findsNothing);
    expect(find.text('0.50 AVM on its way'), findsOneWidget);
    expect(find.text('Voucher bought'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Show more'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('Voucher bought', skipOffstage: false), findsOneWidget);
    expect(find.text('AVM added', skipOffstage: false), findsNWidgets(2));
    expect(find.text('Show more', skipOffstage: false), findsNothing);
    // Filters, and the details of one movement.
    await tester.scrollUntilVisible(
      find.widgetWithText(ChoiceChip, 'Spent'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Spent'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Spent'));
    await tester.pumpAndSettle();
    expect(find.text('AVM added', skipOffstage: false), findsNothing);
    await tester.ensureVisible(find.text('₹1 Amazon India'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('₹1 Amazon India'));
    await tester.pumpAndSettle();
    expect(find.text('ref-1'), findsOneWidget);
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Refunds'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Refunds'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing here yet.', skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Amounts are read exactly', () {
    for (final (units, text) in [
      (40200000, '40.20'),
      (142664, '0.142664'),
      (1290000, '1.29'),
      (1234000000, '1,234'),
    ]) {
      expect(number(units / 1000000), text);
    }
    expect(parseAvm('1'), 1000000);
    expect(parseAvm(' 0.000001 '), 1);
    expect(parseAvm('25.50'), 25500000);
    for (final bad in ['', '.', '1.', '.5', '1.2345678', '-1', '1e3', '1,5']) {
      expect(parseAvm(bad), isNull, reason: bad);
    }
    expect(suggestedUnits(0, 1000000), 0);
    expect(suggestedUnits(200000, 1000000), 1000000);
    expect(suggestedUnits(68620000, 5000000), 70000000);
  });

  test('The balance pays only for what it covers', () {
    final store = Store();
    expect(store.usesDeposits, isFalse);
    expect(store.balanceReason(500), contains('Sign in'));
    store.uid = 'customer';
    store.setDeposit({'units': 20000000, 'incoming': 0});
    expect(store.usesDeposits, isTrue);
    expect(store.balanceReason(500), contains('Add 0.20 AVM'));
    store.setDeposit({'units': 20200000, 'incoming': 0});
    expect(store.balanceReason(500), isEmpty);
    store.clearSession();
    expect(store.deposited, 0);
  });

  test('Orders paid from the balance say so', () {
    final order = {
      'walletMode': 'balance',
      'status': 'failed',
      'units': 20200000,
      'refundedAt': 1,
    };
    expect(payLabel(order), 'Pay with AVM bazaar balance');
    expect(orderHelp(order), contains('20.20 AVM was returned'));
    expect(payLabel({'walletMode': 'injected'}), 'Continue to wallet');
  });
}
