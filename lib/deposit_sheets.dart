import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter_wc/qr_flutter_wc.dart';

import 'store.dart';
import 'style.dart';
import 'wallet_sheets.dart' show CopyRow, appSheet, shortAddress;

enum HubChoice { balance, safePal, qr, connect, disconnect, history }

String _avm(int units) => '${number(units / 1000000)} AVM';

/// Shows the AVM bazaar balance and SafePal, and returns what the customer wants to do.
/// With a [price], it asks which of them pays for the voucher called [voucher].
Future<HubChoice?> showWallets(
  BuildContext context, {
  required int? balance,
  required int incoming,
  required bool canAdd,
  required String wallet,
  required int? walletBalance,
  required String? walletStep,
  int price = 0,
  String voucher = '',
}) => appSheet(
  context,
  Builder(
    builder: (context) {
      void choose(HubChoice choice) => Navigator.pop(context, choice);
      final buying = price > 0;
      final missing = price - (balance ?? 0);
      final enough = buying && missing <= 0;
      final walletShort = price - (walletBalance ?? price);
      Widget button(String label, HubChoice choice, {required bool main}) =>
          main
          ? FilledButton(
              onPressed: () => choose(choice),
              child: Text(label, textAlign: TextAlign.center),
            )
          : OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => choose(choice),
              child: Text(label, textAlign: TextAlign.center),
            );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          t(
            buying ? 'Choose wallet' : 'Your wallets',
            size: 20,
            weight: FontWeight.w700,
          ),
          gap(4),
          t(
            buying
                ? '$voucher  •  ${_avm(price)}'
                : 'Add AVM to your AVM bazaar balance, then buy vouchers.',
            color: muted,
          ),
          gap(16),
          _Panel(
            icon: Icons.savings_outlined,
            title: 'AVM bazaar balance',
            amount: balance == null ? null : _avm(balance),
            detail: incoming > 0
                ? '${_avm(incoming)} on its way'
                : enough
                ? 'Enough for this voucher.'
                : buying
                ? 'You need ${_avm(missing)} more.'
                : 'Add AVM from SafePal or by QR code.',
            children: [
              if (enough)
                button(
                  'Pay with AVM bazaar balance',
                  HubChoice.balance,
                  main: true,
                )
              else if (buying)
                button('Add by QR code', HubChoice.qr, main: false)
              else if (canAdd)
                AddAvmButtons(
                  onSafePal: () => choose(HubChoice.safePal),
                  onQr: () => choose(HubChoice.qr),
                ),
              if (!buying && balance != null) ...[
                gap(4),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => choose(HubChoice.history),
                  child: const Text('View balance history'),
                ),
              ],
            ],
          ),
          gap(12),
          _Panel(
            icon: Icons.account_balance_wallet_outlined,
            title: 'SafePal wallet',
            amount: walletBalance == null ? null : _avm(walletBalance),
            detail: wallet.isEmpty
                ? 'Not connected. Connects with WalletConnect.'
                : walletStep == null
                ? walletShort > 0
                      ? 'You need ${_avm(walletShort)} more in this wallet.'
                      : 'Connected with WalletConnect'
                : 'Linked to your account',
            children: [
              if (wallet.isNotEmpty) ...[
                CopyRow(
                  label: 'Wallet address',
                  value: wallet,
                  shown: shortAddress(wallet),
                ),
                gap(8),
              ],
              if (walletStep != null)
                button(walletStep, HubChoice.connect, main: buying && !enough)
              else if (buying && walletShort <= 0)
                button('Pay with SafePal', HubChoice.safePal, main: !enough),
              if (wallet.isNotEmpty) ...[
                gap(6),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: errorInk,
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => choose(HubChoice.disconnect),
                  icon: const Icon(Icons.link_off_rounded, size: 18),
                  label: const Text('Disconnect'),
                ),
              ],
            ],
          ),
        ],
      );
    },
  ),
);

class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.title,
    required this.amount,
    required this.detail,
    required this.children,
  });
  final IconData icon;
  final String title, detail;
  final String? amount;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            tileIcon(icon, size: 40),
            hgap(12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  t(title, weight: FontWeight.w600),
                  if (amount != null) ...[
                    gap(2),
                    t(
                      amount!,
                      size: 18,
                      color: accent,
                      weight: FontWeight.w800,
                    ),
                  ],
                  gap(2),
                  t(detail, size: 13, color: muted),
                ],
              ),
            ),
          ],
        ),
        if (children.isNotEmpty) ...[gap(14), ...children],
      ],
    ),
  );
}

/// The two ways to add AVM to the balance.
class AddAvmButtons extends StatelessWidget {
  const AddAvmButtons({super.key, required this.onSafePal, required this.onQr});
  final VoidCallback? onSafePal, onQr;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FilledButton.icon(
        onPressed: onSafePal,
        icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
        label: const Text('Add from SafePal'),
      ),
      gap(10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: onQr,
        icon: const Icon(Icons.qr_code_2_rounded, size: 18),
        label: const Text('Add by QR code'),
      ),
    ],
  );
}

/// The amount to suggest when [missing] units are needed: whole AVM, with a little extra because the
/// price can change before the AVM arrives.
int suggestedUnits(int missing, int minUnits) {
  if (missing <= 0) return 0;
  final units = (missing * 1.02 / 1000000).ceil() * 1000000;
  return units < minUnits ? minUnits : units;
}

/// Reads an amount such as 12.5 as units, or returns null when it is not a valid amount.
int? parseAvm(String text) {
  final match = RegExp(r'^(\d{1,9})(?:\.(\d{1,6}))?$').firstMatch(text.trim());
  if (match == null) return null;
  return int.parse(match[1]!) * 1000000 +
      int.parse((match[2] ?? '').padRight(6, '0'));
}

/// Asks how much to add from the connected wallet. Returns the units, or null when the customer stops.
Future<int?> askAmount(
  BuildContext context, {
  required int walletBalance,
  required int minUnits,
  required int missing,
}) => appSheet(
  context,
  AmountSheet(
    walletBalance: walletBalance,
    minUnits: minUnits,
    missing: missing,
  ),
);

class AmountSheet extends StatefulWidget {
  const AmountSheet({
    super.key,
    required this.walletBalance,
    required this.minUnits,
    required this.missing,
  });
  final int walletBalance, minUnits, missing;

  @override
  State<AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<AmountSheet> {
  late final suggested = suggestedUnits(widget.missing, widget.minUnits);
  late final field = TextEditingController(
    text: suggested == 0 ? '' : '${suggested ~/ 1000000}',
  );

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  String get problem {
    if (field.text.trim().isEmpty) return '';
    final units = parseAvm(field.text);
    if (units == null) return 'Enter an amount such as 25 or 25.5.';
    if (units < widget.minUnits) {
      return 'Add at least ${_avm(widget.minUnits)}.';
    }
    if (units >= widget.walletBalance) {
      return 'Your wallet has ${_avm(widget.walletBalance)}. Leave a little for the network fee.';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final units = parseAvm(field.text);
    final ok = units != null && problem.isEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          t('Add from SafePal', size: 20, weight: FontWeight.w700),
          gap(4),
          t('Wallet balance  •  ${_avm(widget.walletBalance)}', color: muted),
          gap(16),
          TextField(
            controller: field,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Amount',
              suffixText: 'AVM',
              errorText: problem.isEmpty ? null : problem,
              errorMaxLines: 3,
            ),
          ),
          if (suggested > 0) ...[
            gap(10),
            t(
              'This voucher needs ${_avm(widget.missing)} from SafePal. The amount includes a little extra in case the price changes. What you do not use stays in your AVM bazaar balance.',
              size: 13,
              color: muted,
              height: 1.4,
            ),
          ],
          gap(18),
          FilledButton(
            onPressed: ok ? () => Navigator.pop(context, units) : null,
            child: const Text('Continue to SafePal'),
          ),
        ],
      ),
    );
  }
}

/// Shows the customer's deposit QR code, or how the [sent] units from their wallet are getting on.
/// While it is open, [load] looks for new deposits. [missing] is what the chosen voucher still needs.
/// With a [price], it returns true when enough has arrived and the customer wants to buy.
Future<bool> showDeposit(
  BuildContext context,
  Json deposit, {
  required String network,
  required Future<Json> Function() load,
  int sent = 0,
  int missing = 0,
  int price = 0,
}) async =>
    await appSheet<bool>(
      context,
      DepositSheet(
        deposit: deposit,
        network: network,
        load: load,
        sent: sent,
        missing: missing,
        price: price,
      ),
    ) ??
    false;

class DepositSheet extends StatefulWidget {
  const DepositSheet({
    super.key,
    required this.deposit,
    required this.network,
    required this.load,
    this.sent = 0,
    this.missing = 0,
    this.price = 0,
  });
  final Json deposit;
  final String network;
  final int sent, missing, price;
  final Future<Json> Function() load;

  @override
  State<DepositSheet> createState() => _DepositSheetState();
}

/// When the latest deposit in [deposit] was credited, or 0.
int _deposits(Json deposit) =>
    rows(deposit['entries'])
        .where((entry) => entry['type'] == 'deposit')
        .fold(0, (latest, entry) {
          final created = entry['created'] as int;
          return created > latest ? created : latest;
        });

class _DepositSheetState extends State<DepositSheet> {
  static const every = Duration(seconds: 4);
  late Json deposit = widget.deposit;
  late final Timer timer = Timer.periodic(every, (_) => look());
  bool looking = false;

  @override
  void initState() {
    super.initState();
    timer;
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  Future<void> look() async {
    if (looking) return;
    looking = true;
    try {
      final latest = await widget.load();
      if (mounted) setState(() => deposit = latest);
    } catch (_) {
      // Tried again in a few seconds.
    } finally {
      looking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final address = deposit['address'] as String;
    final incoming = deposit['incoming'] as int;
    final entries = rows(deposit['entries']);
    final sent = widget.sent;
    // The newest deposit when the screen opened, so one that arrives later can be told apart.
    final arrived = _deposits(deposit) > _deposits(widget.deposit);
    final canBuy =
        arrived && widget.price > 0 && deposit['units'] >= widget.price;
    final suggested = suggestedUnits(widget.missing, deposit['minUnits']);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        t(
          sent > 0 ? 'Adding ${_avm(sent)}' : 'Add AVM',
          size: 20,
          weight: FontWeight.w700,
        ),
        gap(4),
        t(
          sent > 0
              ? 'Approved in your wallet. It usually takes 1 to 3 minutes. Do not send it again.'
              : 'Scan this code with any wallet that holds AVM, or copy the address.',
          color: muted,
          height: 1.4,
        ),
        gap(16),
        if (sent == 0) ...[
          Center(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: QrImageView(
                data: address,
                size: 200,
                errorCorrectionLevel: QrErrorCorrectLevel.M,
                semanticsLabel: 'Your deposit address as a QR code',
              ),
            ),
          ),
          gap(14),
          CopyRow(label: 'Your deposit address', value: address),
          gap(12),
          Container(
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
                    'Send only AVM Coin on the ${widget.network} network. Other coins or networks will be lost. Send at least ${_avm(deposit['minUnits'])}. It usually arrives in 1 to 3 minutes.',
                    size: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (suggested > 0) ...[
            gap(12),
            t(
              'For the voucher you chose, send about ${_avm(suggested)}. What you do not use stays in your AVM bazaar balance.',
              size: 13,
              height: 1.4,
            ),
          ],
          gap(16),
        ],
        Row(
          children: [
            Expanded(child: t('AVM bazaar balance', color: muted)),
            t(
              _avm(deposit['units']),
              size: 18,
              color: accent,
              weight: FontWeight.w800,
            ),
          ],
        ),
        gap(8),
        Row(
          children: [
            if (arrived && incoming == 0)
              const Icon(Icons.check_circle, size: 16, color: successInk)
            else
              const SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(color: accent, strokeWidth: 2),
              ),
            hgap(10),
            Expanded(
              child: t(
                incoming > 0
                    ? '${_avm(incoming)} received. Confirming on the network.'
                    : arrived
                    ? 'AVM added. You can buy a voucher now.'
                    : sent > 0
                    ? 'Waiting for the network. You can close this screen.'
                    : 'Waiting for a deposit. You can close this screen.',
                size: 13,
                color: muted,
              ),
            ),
          ],
        ),
        if (entries.isNotEmpty) ...[
          gap(14),
          const Divider(color: line),
          gap(6),
          t('Recent', weight: FontWeight.w600),
          for (final entry in entries.take(5)) ...[
            gap(8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      t(switch (entry['type']) {
                        'deposit' => 'AVM added',
                        'purchase' => 'Voucher',
                        _ => 'Refund',
                      }),
                      t(dateTime(entry['created']), size: 12, color: muted),
                    ],
                  ),
                ),
                t(
                  '${entry['type'] == 'purchase' ? '−' : '+'}${_avm(entry['units'])}',
                  weight: FontWeight.w600,
                  color: entry['type'] == 'purchase' ? ink : successInk,
                ),
              ],
            ),
          ],
        ],
        gap(18),
        FilledButton(
          onPressed: () => Navigator.pop(context, canBuy),
          child: Text(canBuy ? 'Buy voucher' : 'Done'),
        ),
      ],
    );
  }
}
