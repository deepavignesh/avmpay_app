import 'dart:async';

import 'package:avm_bazaar/main.dart';
import 'package:avm_bazaar/splash.dart';
import 'package:avm_bazaar/wallet.dart';
import 'package:avm_bazaar/wallet_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const network = {
  'id': '0x11d7',
  'name': 'AVM',
  'rpcUrl': 'https://rpc.avmcoin.in/',
  'symbol': 'AVM',
};
const address = '0x1111111111111111111111111111111111112222';

void main() {
  late BuildContext page;
  Future<void> open(WidgetTester tester, {double scale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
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

  testWidgets('The connect sheet returns the chosen way to connect', (
    tester,
  ) async {
    for (final (label, choice) in [
      ('Connect SafePal', WalletChoice.app),
      ('SafePal is on another phone', WalletChoice.qr),
    ]) {
      await open(tester, scale: 1.5);
      final result = showConnectWallet(page, network);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(await result, choice);
    }
    final closed = showConnectWallet(page, network);
    await tester.pumpAndSettle();
    final help = find.text('SafePal cannot find the AVM network?');
    await tester.ensureVisible(help);
    await tester.pumpAndSettle();
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.text('4567'), findsOneWidget);
    Navigator.pop(page);
    await tester.pumpAndSettle();
    expect(await closed, isNull);
  });

  testWidgets('The wallet sheet disconnects only when asked', (tester) async {
    for (final (label, disconnect) in [
      ('Done', false),
      ('Disconnect wallet', true),
    ]) {
      await open(tester);
      final result = showWallet(
        page,
        address: address,
        balance: disconnect ? null : '52',
        network: 'AVM',
      );
      await tester.pumpAndSettle();
      expect(find.text('0x1111…2222'), findsOneWidget);
      expect(
        find.text(disconnect ? 'Balance unavailable' : '52 AVM'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(await result, disconnect);
    }
  });

  testWidgets('Waiting for the wallet ends with it or when cancelled', (
    tester,
  ) async {
    await open(tester);
    final wallet = Completer<String>();
    final done = waitForWallet(page, 'Confirm', 'Detail', wallet.future);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Confirm'), findsOneWidget);
    wallet.complete('signed');
    await tester.pumpAndSettle();
    expect(await done, 'signed');
    expect(find.text('Confirm'), findsNothing);

    final never = Completer<String>();
    final cancelled = expectLater(
      waitForWallet(page, 'Confirm', 'Detail', never.future),
      throwsA(isA<WalletFlowError>()),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await cancelled;
    never.completeError(StateError('late'));
    await tester.pumpAndSettle();

    final failed = expectLater(
      waitForWallet(page, 'Confirm', 'Detail', Future.error(StateError('no'))),
      throwsStateError,
    );
    await tester.pumpAndSettle();
    await failed;
    expect(find.text('Confirm'), findsNothing);
  });

  testWidgets('A waiting payment can reopen the wallet', (tester) async {
    await open(tester);
    final wallet = Completer<String>();
    var opened = 0;
    final done = waitForWallet(
      page,
      'Confirm the payment',
      'Detail',
      wallet.future,
      openWallet: () async => ++opened > 1,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Open wallet'));
    await tester.pump();
    expect(
      find.textContaining('Open your wallet app yourself'),
      findsOneWidget,
    );
    await tester.tap(find.text('Open wallet'));
    await tester.pump();
    expect(find.textContaining('Open your wallet app yourself'), findsNothing);
    expect(opened, 2);
    wallet.complete('0xhash');
    await tester.pumpAndSettle();
    expect(await done, '0xhash');
  });

  testWidgets('The logo shows until the app has loaded', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(const AvmBazaar());
    expect(find.byType(Splash), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(Splash), findsNothing);
    expect(find.text('Email me payment and voucher updates'), findsNothing);
  });
}
