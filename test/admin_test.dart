import 'package:avm_bazaar/admin.dart';
import 'package:avm_bazaar/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FinanceStore extends Store {
  Json? reportRequest;

  @override
  Future<Json> call(String name, [Json? data]) async => switch (data?['view']) {
    'session' => {'role': 'finance'},
    'orders' => {
      'after': '',
      'orders': [
        {
          'id': 'order-example',
          'user': 'customer-example',
          'status': 'payment_detected',
          'created': 1700000000000,
          'value': 500,
          'units': 20200000,
          'txHash': 'hash-example',
        },
      ],
    },
    'reports' => _report(data!),
    _ => throw StateError('Unexpected request: $data'),
  };

  Json _report(Json data) {
    reportRequest = data;
    return {
      'orders': 2,
      'paid': 2,
      'issued': 1,
      'avmUnits': '40400000',
      'paymentValuePaise': 101000,
      'voucherValue': 500,
      'commissionsPaise': 1000,
      'failed': 0,
      'manualReview': 0,
      'providerAttempts': 1,
      'meanFulfillmentMs': 2000,
    };
  }
}

void main() {
  testWidgets('Gift cards searches the full bundled catalogue', (tester) async {
    final store = _FinanceStore();
    addTearDown(store.close);
    await tester.pumpWidget(MaterialApp(home: AdminDashboard(store: store)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Gift cards'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 24 of 328 gift cards'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zudio');
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 of 1 gift cards'), findsOneWidget);
    expect(find.text('Zudio'), findsOneWidget);
    expect(find.textContaining('Sample amounts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Finance opens payment details and period reports', (
    tester,
  ) async {
    final store = _FinanceStore();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(home: AdminDashboard(store: store)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('₹500 · Payment Detected'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('hash-example', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Copy CSV'), findsOneWidget);
    await tester.tap(find.text('Daily'));
    await tester.pumpAndSettle();
    expect(store.reportRequest!['to'] - store.reportRequest!['from'], 86400000);
    expect(find.textContaining('40.4', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
