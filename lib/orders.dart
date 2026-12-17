import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'store.dart';
import 'style.dart';
import 'wallet_sheets.dart' show CopyRow, appSheet;

/// What customers see instead of the internal status names.
const customerLabels = {
  'order_created': 'Not paid yet',
  'awaiting_payment': 'Waiting for payment',
  'payment_detected': 'Confirming payment',
  'payment_confirmed': 'Payment confirmed',
  'voucher_processing': 'Preparing voucher',
  'voucher_issued': 'Voucher ready',
  'completed': 'Received',
  'failed': 'Payment failed',
  'expired': 'Expired',
  'manual_review': 'Being checked',
};

enum OrderGroup {
  all('All'),
  open('In progress'),
  ready('Vouchers'),
  ended('Ended');

  const OrderGroup(this.label);
  final String label;
}

OrderGroup orderGroup(Json order) => switch (orderStatus(order)) {
  'voucher_issued' || 'completed' => OrderGroup.ready,
  'failed' || 'expired' => OrderGroup.ended,
  _ => OrderGroup.open,
};

/// Whether the customer can still pay for the order.
bool payable(Json order) =>
    ['order_created', 'awaiting_payment'].contains(orderStatus(order)) &&
    order['expires'] is int &&
    (order['expires'] as int) > DateTime.now().millisecondsSinceEpoch;

/// The button that pays for the order.
String payLabel(Json order) => order['fundFrom'] != null
    ? 'Pay with SafePal'
    : fromBalance(order)
    ? 'Pay with AVM bazaar balance'
    : 'Continue to wallet';

/// Whether a payment the app did not see can be added by its transaction hash.
bool canAddHash(Json order) =>
    ['awaiting_payment', 'expired'].contains(orderStatus(order)) &&
    order['paymentStartedAt'] != null;

String _confirming(Json order, int? needed) {
  final done = order['confirmations'];
  if (needed == null || done is! int) return 'Confirming on the AVM network.';
  return done >= needed
      ? 'Almost done. Final check on the AVM network.'
      : '$done of $needed confirmations on the AVM network.';
}

/// What is happening with the order and what the customer should do.
String orderHelp(Json order, {int? confirmations}) => switch (orderStatus(
  order,
)) {
  'order_created' || 'awaiting_payment'
      when payable(order) && order['fundFrom'] != null =>
    'Approve it in SafePal before ${timeOnly(order['expires'])}. Already approved? Do not send it again.',
  'order_created' || 'awaiting_payment'
      when payable(order) && fromBalance(order) =>
    'Pay with your AVM bazaar balance before ${timeOnly(order['expires'])}.',
  'order_created' || 'awaiting_payment' when payable(order) =>
    'Pay before ${timeOnly(order['expires'])}. Already paid? Wait a few minutes and do not pay again.',
  'order_created' ||
  'awaiting_payment' => 'The time to pay has ended. Checking for a payment.',
  'payment_detected' =>
    '${_confirming(order, confirmations)} This usually takes 1 to 3 minutes. You can close the app.',
  'payment_confirmed' || 'voucher_processing' =>
    'Your payment is confirmed. Your voucher is on its way.',
  'voucher_issued' => 'Your voucher is ready to use.',
  'completed' => 'You marked this voucher as received.',
  'manual_review' =>
    'Our team is checking this order. Please do not pay again.',
  'failed' when order['refundedAt'] != null =>
    'This order could not be completed. ${number(order['units'] / 1000000)} AVM was returned to your AVM bazaar balance.',
  'failed' || 'expired'
      when order['fundFrom'] != null && order['paymentStartedAt'] != null =>
    'This order was not completed. If you sent AVM, it is in your AVM bazaar balance or arrives there in a few minutes.',
  'failed' => 'The payment did not go through. You can place a new order.',
  'expired' =>
    order['paymentStartedAt'] == null
        ? 'This order was not paid in time. You can place a new one.'
        : 'No payment was found in time. If you did pay, do not pay again: payments found late are added within a few minutes.',
  _ => '',
};

(Color, Color) _tone(Json order) => switch (orderGroup(order)) {
  OrderGroup.ready => (successInk, const Color(0xff17352b)),
  OrderGroup.ended => (errorInk, errorSurface),
  _ => (accent, accentSurface),
};

class StatusPill extends StatelessWidget {
  const StatusPill(this.order, {super.key});
  final Json order;

  @override
  Widget build(BuildContext context) {
    final (color, fill) = _tone(order);
    final status = orderStatus(order);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(20),
      ),
      child: t(
        order['refundedAt'] != null
            ? 'Refunded'
            : customerLabels[status] ?? status,
        size: 12,
        color: color,
        weight: FontWeight.w700,
      ),
    );
  }
}

Widget _card({required Widget child, VoidCallback? onTap}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Material(
    color: surface,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: line),
      borderRadius: BorderRadius.circular(16),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  ),
);

Widget _heading(Json order, Widget logo, String detail, {bool arrow = false}) =>
    Row(
      children: [
        SizedBox(width: 48, child: Center(child: logo)),
        hgap(12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '₹${number(order['value'])} ${voucherBrand(order)} voucher',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
              gap(3),
              t(detail, size: 12, color: muted),
            ],
          ),
        ),
        if (arrow) ...[
          hgap(8),
          const Icon(Icons.chevron_right, color: muted, size: 22),
        ],
      ],
    );

/// A bought voucher, with its code one tap away.
class VoucherCard extends StatelessWidget {
  const VoucherCard({
    super.key,
    required this.order,
    required this.logo,
    this.onCode,
    this.onDetails,
  });
  final Json order;
  final Widget logo;
  final VoidCallback? onCode, onDetails;

  @override
  Widget build(BuildContext context) {
    final expires = order['voucherExpires'];
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading(
            order,
            logo,
            'Bought ${dateOnly(order['issuedAt'] ?? order['created'])}',
          ),
          gap(12),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(order),
              if (expires is int)
                t('Use by ${dateOnly(expires)}', size: 12, color: muted),
            ],
          ),
          gap(14),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: onCode,
                  child: const FittedBox(child: Text('View code')),
                ),
              ),
              hgap(10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: onDetails,
                  child: const FittedBox(child: Text('Details')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One order in Activity. Orders still moving say what is happening.
class ActivityCard extends StatelessWidget {
  const ActivityCard({
    super.key,
    required this.order,
    required this.logo,
    this.confirmations,
    this.onTap,
    this.onPay,
  });
  final Json order;
  final Widget logo;
  final int? confirmations;
  final VoidCallback? onTap, onPay;

  @override
  Widget build(BuildContext context) {
    final units = order['units'];
    return _card(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading(order, logo, dateTime(order['created']), arrow: true),
          gap(12),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(order),
              if (units is int)
                t('${number(units / 1000000)} AVM', size: 12, color: muted),
            ],
          ),
          if (orderGroup(order) == OrderGroup.open) ...[
            gap(10),
            t(
              orderHelp(order, confirmations: confirmations),
              size: 13,
              color: muted,
              height: 1.4,
            ),
          ],
          if (onPay != null && payable(order)) ...[
            gap(12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onPay,
                child: Text(payLabel(order)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _Step { done, active, waiting, stopped }

/// Order placed, payment confirmed, voucher ready.
class OrderSteps extends StatelessWidget {
  const OrderSteps(
    this.order, {
    super.key,
    this.confirmations,
    this.paying = false,
  });
  final Json order;
  final int? confirmations;

  /// Whether the payment is being made right now.
  final bool paying;

  @override
  Widget build(BuildContext context) {
    final status = orderStatus(order);
    final ready = issuedVoucher(order);
    final paid =
        ready ||
        order['paidAt'] != null ||
        ['payment_confirmed', 'voucher_processing'].contains(status);
    final ended = orderGroup(order) == OrderGroup.ended;
    final payment = paid
        ? _Step.done
        : ended
        ? _Step.stopped
        : _Step.active;
    final steps = [
      ('Order placed', dateTime(order['created']), _Step.done),
      (
        paid ? 'Payment confirmed' : 'Payment',
        order['paidAt'] != null
            ? dateTime(order['paidAt'])
            : switch (status) {
                'payment_detected' => _confirming(order, confirmations),
                'manual_review' => paid ? '' : 'Being checked by our team.',
                'failed' => 'Did not go through.',
                'expired' => 'Not found in time.',
                _ when paid => '',
                _ when paying => 'Paying from your AVM bazaar balance.',
                _ =>
                  fromBalance(order) && order['fundFrom'] == null
                      ? 'Waiting for you to confirm.'
                      : 'Approve it in your wallet app.',
              },
        payment,
      ),
      (
        'Voucher ready',
        ready
            ? order['issuedAt'] == null
                  ? ''
                  : dateTime(order['issuedAt'])
            : order['refundedAt'] != null
            ? 'Refunded to your AVM bazaar balance.'
            : paid && status == 'manual_review'
            ? 'Being checked by our team.'
            : '',
        ready
            ? _Step.done
            : order['refundedAt'] != null
            ? _Step.stopped
            : paid
            ? _Step.active
            : _Step.waiting,
      ),
    ];
    return Column(
      children: [
        for (final (i, (title, detail, step)) in steps.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  children: [
                    Icon(
                      switch (step) {
                        _Step.done => Icons.check_circle,
                        _Step.active => Icons.timelapse,
                        _Step.waiting => Icons.radio_button_unchecked,
                        _Step.stopped => Icons.cancel,
                      },
                      size: 22,
                      color: switch (step) {
                        _Step.done => successInk,
                        _Step.active => accent,
                        _Step.waiting => line,
                        _Step.stopped => errorInk,
                      },
                    ),
                    if (i < steps.length - 1)
                      Expanded(child: Container(width: 2, color: line)),
                  ],
                ),
                hgap(12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: 1,
                      bottom: i < steps.length - 1 ? 16 : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        t(
                          title,
                          weight: FontWeight.w600,
                          color: step == _Step.waiting ? muted : ink,
                        ),
                        if (detail.isNotEmpty) ...[
                          gap(2),
                          t(detail, size: 12, color: muted),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A label and value on one line. Long values and large text wrap instead of overflowing.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.value, {super.key, this.size = 14});
  final String label, value;
  final double size;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    // The value moves below the label when large text leaves no room beside it.
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          t(label, color: muted, size: size),
          Text(
            value,
            style: TextStyle(
              fontSize: size,
              height: 1.3,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Shows an order. Returns 'code', 'pay', 'received' or 'hash' for the chosen action.
Future<String?> showOrder(
  BuildContext context,
  Json order, {
  required Widget logo,
  int? confirmations,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: surface,
  constraints: const BoxConstraints(maxWidth: 520),
  builder: (context) {
    void choose(String action) => Navigator.pop(context, action);
    final issued = issuedVoucher(order);
    final outlined = OutlinedButton.styleFrom(minimumSize: const Size(0, 48));
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _heading(order, logo, dateTime(order['created'])),
            gap(14),
            Align(alignment: Alignment.centerLeft, child: StatusPill(order)),
            gap(10),
            t(
              orderHelp(order, confirmations: confirmations),
              color: muted,
              height: 1.4,
            ),
            gap(18),
            OrderSteps(order, confirmations: confirmations),
            gap(14),
            const Divider(color: line),
            gap(6),
            AmountRow('Voucher value', '₹${number(order['value'])}'),
            if (order['fee'] != null)
              AmountRow('Service fee', '₹${number(order['fee'] / 100)}'),
            if (order['units'] != null)
              AmountRow(
                issued || order['paidAt'] != null ? 'You paid' : 'Total',
                '${number(order['units'] / 1000000)} AVM',
              ),
            if (order['rate'] != null)
              AmountRow('Rate', '1 AVM = ₹${number(order['rate'] / 100)}'),
            if (order['voucherExpires'] != null)
              AmountRow('Use by', dateOnly(order['voucherExpires'])),
            Theme(
              data: Theme.of(context)
                  .copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                iconColor: accent,
                title: t('Order and payment references', color: muted),
                children: [
                  CopyRow(label: 'Order reference', value: '${order['id']}'),
                  if (order['txHash'] != null)
                    CopyRow(label: 'Transaction hash', value: order['txHash']),
                  if (order['sender'] != null && !fromBalance(order))
                    CopyRow(label: 'Wallet address', value: order['sender']),
                ],
              ),
            ),
            gap(10),
            if (issued)
              FilledButton(
                onPressed: () => choose('code'),
                child: const Text('View code'),
              ),
            if (live && payable(order))
              FilledButton(
                onPressed: () => choose('pay'),
                child: Text(payLabel(order)),
              ),
            if (live && orderStatus(order) == 'voucher_issued') ...[
              gap(10),
              OutlinedButton(
                style: outlined,
                onPressed: () => choose('received'),
                child: const Text('Mark as received'),
              ),
            ],
            if (live && canAddHash(order)) ...[
              gap(10),
              OutlinedButton(
                style: outlined,
                onPressed: () => choose('hash'),
                child: const Text('I already paid'),
              ),
            ],
            gap(6),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  },
);

/// Asks the customer to confirm the payment. [left] is what stays in the balance afterwards.
Future<bool> showReview(
  BuildContext context,
  Json order, {
  required String from,
  required String fromDetail,
  int? left,
}) async {
  final total = '${number(order['units'] / 1000000)} AVM';
  final quick = left != null;
  return await appSheet<bool>(
        context,
        Builder(
          builder: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${voucherBrand(order)} voucher',
                textAlign: TextAlign.center,
                style: const TextStyle(color: muted, fontSize: 15),
              ),
              gap(6),
              Text(
                '₹${number(order['value'])}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                ),
              ),
              gap(18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  border: Border.all(color: line),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    tileIcon(
                      quick
                          ? Icons.savings_outlined
                          : Icons.account_balance_wallet_outlined,
                      size: 40,
                    ),
                    hgap(12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          t('Paying from', size: 12, color: muted),
                          t(from, weight: FontWeight.w700),
                          t(fromDetail, size: 13, color: muted),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              gap(12),
              AmountRow('Voucher value', '₹${number(order['value'])}'),
              if (order['fee'] != null)
                AmountRow('Service fee', '₹${number(order['fee'] / 100)}'),
              AmountRow('Total', total, size: 17),
              if (left != null && left >= 0)
                AmountRow('Left after paying', '${number(left / 1000000)} AVM'),
              gap(12),
              CustomerNotes([
                if (quick)
                  'Your voucher is usually ready in a few seconds.'
                else ...[
                  'SafePal opens next. Approve the payment once, then come back here.',
                  'It then takes about 2 minutes. You can close the app while it confirms.',
                ],
                if (order['expires'] is int)
                  'This price is held until ${timeOnly(order['expires'])}.',
                'Payments cannot be reversed, so check the voucher and amount.',
              ]),
              gap(18),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
                onPressed: () => Navigator.pop(context, true),
                child: Text('Pay $total'),
              ),
              gap(4),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Not now'),
              ),
            ],
          ),
        ),
      ) ??
      false;
}

/// Short points the customer should know, one per line.
class CustomerNotes extends StatelessWidget {
  const CustomerNotes(this.notes, {super.key});
  final List<String> notes;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: accentSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      children: [
        for (final (i, note) in notes.indexed) ...[
          if (i > 0) gap(8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.check_rounded, size: 16, color: accent),
              ),
              hgap(8),
              Expanded(child: t(note, size: 13, height: 1.4)),
            ],
          ),
        ],
      ],
    ),
  );
}

/// Follows a payment with [load] until it ends. Returns the order when the customer wants to see the code.
Future<Json?> showProgress(
  BuildContext context,
  Json order, {
  required Future<Json> Function() load,
  Future<void> Function()? pay,
  int? confirmations,
}) => appSheet(
  context,
  ProgressSheet(
    order: order,
    load: load,
    pay: pay,
    confirmations: confirmations,
  ),
);

/// Tells the customer something they need to read, until they close it.
Future<void> showNotice(BuildContext context, String title, String detail) =>
    appSheet<void>(
      context,
      Builder(
        builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.info_outline, size: 56, color: accent),
            gap(12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            gap(8),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, height: 1.4),
            ),
            gap(20),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );

class ProgressSheet extends StatefulWidget {
  const ProgressSheet({
    super.key,
    required this.order,
    required this.load,
    this.pay,
    this.confirmations,
  });
  final Json order;
  final Future<Json> Function() load;

  /// Pays for the order while the sheet is open. It is safe to call again: an order is paid only once.
  final Future<void> Function()? pay;
  final int? confirmations;

  @override
  State<ProgressSheet> createState() => _ProgressSheetState();
}

class _ProgressSheetState extends State<ProgressSheet> {
  late Json order = widget.order;
  Timer? timer;
  Future<bool>? looking;
  bool paying = false, offline = false;
  int seconds = 0;

  /// Why the payment was not made.
  String refused = '';
  bool get open => orderGroup(order) == OrderGroup.open;

  @override
  void initState() {
    super.initState();
    if (issuedVoucher(order)) unawaited(HapticFeedback.mediumImpact());
    if (!open) return;
    // Looks every second while something is about to change, and less often while the network confirms.
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.pay != null || order['paidAt'] != null || ++seconds % 3 == 0) {
        look();
      }
    });
    if (widget.pay != null) pay();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  /// Pays, and after a lost connection finds out what happened instead of reporting a failure.
  Future<void> pay() async {
    if (paying) return;
    setState(() {
      paying = true;
      refused = '';
    });
    for (var tries = 1; mounted && tries <= 5; tries++) {
      try {
        await widget.pay!();
        await look();
        break;
      } catch (error) {
        if (!mounted) return;
        final signedOut =
            error is ApiException && error.code == 'unauthenticated';
        if (signedOut ||
            !connectionLost(error) &&
                await look() &&
                open &&
                order['paidAt'] == null) {
          if (mounted) setState(() => refused = actionError(error));
          break;
        }
        if (!mounted || !open || order['paidAt'] != null) break;
        setState(() => offline = true);
        await Future<void>.delayed(const Duration(seconds: 2));
        // The payment may have gone through although its answer was lost.
        if (!mounted) return;
        await look();
        if (!open || order['paidAt'] != null) break;
      }
    }
    if (!mounted) return;
    setState(() {
      paying = false;
      if (open && order['paidAt'] == null && refused.isEmpty) {
        refused = unconfirmed;
      }
    });
  }

  static const unconfirmed =
      'We could not confirm your payment. Check your internet connection, then try again. It is safe: an order is never paid twice.';

  /// Returns whether the latest state of the order is known.
  Future<bool> look() => looking ??= _look().whenComplete(() => looking = null);

  Future<bool> _look() async {
    try {
      final latest = await widget.load();
      if (!mounted) return false;
      final issued = issuedVoucher(order);
      setState(() {
        order = latest;
        offline = false;
      });
      if (!open) timer?.cancel();
      if (!issued && issuedVoucher(order)) {
        unawaited(HapticFeedback.mediumImpact());
      }
      return true;
    } catch (_) {
      // Tried again soon.
      if (mounted && !offline) setState(() => offline = true);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = issuedVoucher(order);
    final paid = order['paidAt'] != null;
    final review = orderStatus(order) == 'manual_review';
    final failed = refused.isNotEmpty && open && !paid;
    final fromHere = widget.pay != null && open && !paid && !review;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: SizedBox.square(
            dimension: 76,
            child: ready
                ? const Icon(Icons.check_circle, size: 76, color: successInk)
                : review
                ? const Icon(Icons.support_agent, size: 64, color: accent)
                : open && !failed
                ? const Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(
                      color: accent,
                      strokeWidth: 5,
                    ),
                  )
                : const Icon(Icons.error_outline, size: 70, color: errorInk),
          ),
        ),
        gap(14),
        Text(
          ready
              ? 'Payment successful'
              : review
              ? 'We are checking this order'
              : failed
              ? 'Payment not completed'
              : open
              ? paid
                    ? 'Paid. Getting your voucher'
                    : fromHere
                    ? 'Paying…'
                    : 'Confirming your payment'
              : 'Order not completed',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        gap(4),
        Text(
          '${voucherBrand(order)} ₹${number(order['value'])}  •  ${number(order['units'] / 1000000)} AVM',
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted),
        ),
        gap(18),
        if (!failed) ...[
          OrderSteps(
            order,
            confirmations: widget.confirmations,
            paying: fromHere,
          ),
          gap(14),
        ],
        t(
          failed
              ? refused == unconfirmed
                    ? refused
                    : '$refused\n\nNo AVM was taken from your AVM bazaar balance.'
              : offline && open
              ? 'Your connection is slow. We are checking your payment, so please do not pay again. You can also see it in Activity.'
              : fromHere
              ? 'This takes a few seconds.'
              : orderHelp(order, confirmations: widget.confirmations),
          color: muted,
          height: 1.4,
        ),
        gap(18),
        if (failed && payable(order)) ...[
          FilledButton(onPressed: pay, child: const Text('Try again')),
          gap(10),
        ],
        if (ready)
          FilledButton(
            onPressed: () => Navigator.pop(context, order),
            child: const Text('View code'),
          )
        else
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
      ],
    );
  }
}

/// A voucher code or PIN in large type, with its own copy button.
class CodeBox extends StatefulWidget {
  const CodeBox({super.key, required this.label, required this.value});
  final String label, value;

  @override
  State<CodeBox> createState() => _CodeBoxState();
}

class _CodeBoxState extends State<CodeBox> {
  bool copied = false;

  Future<void> copy() async {
    await Clipboard.setData(ClipboardData(text: widget.value));
    if (mounted) setState(() => copied = true);
  }

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
    decoration: BoxDecoration(
      color: bg,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              t(widget.label, size: 12, color: muted),
              gap(2),
              SelectableText(
                widget.value,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: copy,
          child: Text(
            copied ? 'Copied' : 'Copy',
            semanticsLabel:
                '${copied ? 'Copied' : 'Copy'} ${widget.label.toLowerCase()}',
          ),
        ),
      ],
    ),
  );
}

/// Tells customers what happens from choosing a voucher to getting its code.
class ProcessNote extends StatelessWidget {
  const ProcessNote({super.key, this.confirmations, this.deposits = false});
  final int? confirmations;

  /// Whether customers pay from a balance they fill from a wallet or by QR code.
  final bool deposits;

  @override
  Widget build(BuildContext context) {
    final steps = live
        ? [
            (
              'Choose your voucher',
              deposits ? 'Pick a gift card and value to see the price in AVM.' : 'Pick a gift card and value, connect your wallet and tap Buy now.',
            ),
            (
              deposits
                  ? 'Tap Buy now and choose a wallet'
                  : 'Approve the payment',
              deposits
                  ? 'Pay with your AVM bazaar balance or with SafePal. You can also add AVM by QR code. New AVM usually arrives in 1 to 3 minutes.'
                  : 'Your wallet app opens. Check the amount and approve it before the order expires.',
            ),
            (
              deposits ? 'Confirm the purchase' : 'Wait for confirmation',
              deposits
                  ? 'Check the price and confirm. AVM you do not use stays in your AVM bazaar balance.'
                  : 'The AVM network confirms your payment${confirmations == null ? '' : ' $confirmations times'}. This usually takes 1 to 3 minutes. You can close the app.',
            ),
            (
              'Get your code',
              'Your voucher appears in My vouchers. Tap View code to use it.',
            ),
          ]
        : const [
            ('Connect your wallet', 'The demo wallet holds simulated AVM.'),
            ('Confirm your AVM payment', 'No real money is used.'),
            ('Get your code', 'View your demo code in My vouchers.'),
          ];
    return box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          t('How it works', size: 17, weight: FontWeight.w700),
          gap(14),
          for (final (i, (title, detail)) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: accentSurface,
                    child: MediaQuery.withNoTextScaling(
                      child: t(
                        '${i + 1}',
                        size: 13,
                        color: accent,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  hgap(12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        t(title, weight: FontWeight.w600),
                        gap(2),
                        t(detail, size: 13, color: muted, height: 1.4),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (live) const PaymentNote(),
        ],
      ),
    );
  }
}

/// The points customers must know before they approve a payment.
class PaymentNote extends StatelessWidget {
  const PaymentNote({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: accentSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, size: 18, color: accent),
        hgap(10),
        Expanded(
          child: t(
            'Pay only once. If your order or balance does not update straight away, wait a few minutes and check Activity. AVM payments cannot be reversed, so check the voucher and amount first.',
            size: 13,
            height: 1.4,
          ),
        ),
      ],
    ),
  );
}
