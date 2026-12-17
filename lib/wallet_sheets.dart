import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'store.dart';
import 'style.dart';
import 'wallet.dart' show WalletFlowError;

enum WalletChoice { app, qr }

/// 0x39C6…AbEa
String shortAddress(String address) => address.length < 12
    ? address
    : '${address.substring(0, 6)}…${address.substring(address.length - 4)}';

/// A panel that slides up from the bottom.
Future<T?> appSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: surface,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (_) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: child,
        ),
      ),
    );

Future<WalletChoice?> showConnectWallet(BuildContext context, Json network) =>
    appSheet(context, ConnectWalletSheet(network: network));

/// Returns true when the customer chose to disconnect.
Future<bool> showWallet(
  BuildContext context, {
  required String address,
  required String? balance,
  required String network,
}) async =>
    await appSheet<bool>(
      context,
      WalletSheet(address: address, balance: balance, network: network),
    ) ??
    false;

/// Says what is happening until [task] ends. Cancelling stops the wait. [openWallet] adds a button that
/// opens the wallet app.
Future<T> waitForWallet<T>(
  BuildContext context,
  String title,
  String detail,
  Future<T> task, {
  Future<bool> Function()? openWallet,
  String cancelled = 'Wallet connection cancelled.',
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) =>
        WalletWait(title: title, detail: detail, openWallet: openWallet),
  );
  navigator.push(route);
  try {
    return await Future.any([
      task,
      route.popped.then<T>((_) => throw WalletFlowError(cancelled)),
    ]);
  } finally {
    if (route.isActive) navigator.removeRoute(route);
  }
}

class WalletWait extends StatefulWidget {
  const WalletWait({
    super.key,
    required this.title,
    required this.detail,
    this.openWallet,
  });
  final String title, detail;
  final Future<bool> Function()? openWallet;

  @override
  State<WalletWait> createState() => _WalletWaitState();
}

class _WalletWaitState extends State<WalletWait> {
  bool openFailed = false;

  Future<void> open() async {
    final opened = await widget.openWallet!();
    if (mounted) setState(() => openFailed = !opened);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: surface,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        gap(8),
        const CircularProgressIndicator(color: accent, strokeWidth: 3),
        gap(22),
        Text(
          widget.title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        gap(8),
        Text(
          widget.detail,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, height: 1.4),
        ),
        if (widget.openWallet != null) ...[
          gap(18),
          FilledButton(onPressed: open, child: const Text('Open wallet')),
        ],
        if (openFailed) ...[
          gap(10),
          t(
            'Open your wallet app yourself and look for the payment request.',
            size: 13,
            color: muted,
          ),
        ],
      ],
    ),
    actionsAlignment: MainAxisAlignment.center,
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
    ],
  );
}

class ConnectWalletSheet extends StatelessWidget {
  const ConnectWalletSheet({super.key, required this.network});
  final Json network;

  static const steps = [
    ('Open SafePal', 'Install the SafePal app first if you do not have it.'),
    ('Approve the connection', 'SafePal asks you to connect.'),
    ('Confirm it is yours', 'Sign a message. It is free and sends no AVM.'),
  ];

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          tileIcon(Icons.account_balance_wallet_outlined, size: 44),
          hgap(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                t('Connect SafePal wallet', size: 20, weight: FontWeight.w700),
                gap(2),
                t('Pay for vouchers with it.', color: muted),
              ],
            ),
          ),
        ],
      ),
      gap(20),
      for (final (i, (title, detail)) in steps.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: accentSurface,
                child: t(
                  '${i + 1}',
                  size: 13,
                  color: accent,
                  weight: FontWeight.w700,
                ),
              ),
              hgap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    t(title, size: 15, weight: FontWeight.w600),
                    gap(2),
                    t(detail, size: 13, color: muted),
                  ],
                ),
              ),
            ],
          ),
        ),
      gap(4),
      FilledButton(
        onPressed: () => Navigator.pop(context, WalletChoice.app),
        child: const Text('Connect SafePal'),
      ),
      gap(10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: () => Navigator.pop(context, WalletChoice.qr),
        icon: const Icon(Icons.qr_code_2_rounded, size: 20),
        label: const Text('SafePal is on another phone'),
      ),
      gap(12),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          iconColor: accent,
          title: t('SafePal cannot find the AVM network?', size: 14),
          children: [
            t(
              'In SafePal, add a custom network with these details, then connect again.',
              size: 13,
              color: muted,
            ),
            gap(8),
            for (final (label, value) in [
              ('Network name', '${network['name']}'),
              ('RPC URL', '${network['rpcUrl']}'),
              ('Chain ID', '${int.tryParse('${network['id']}') ?? ''}'),
              ('Currency symbol', '${network['symbol']}'),
            ])
              CopyRow(label: label, value: value),
          ],
        ),
      ),
      gap(4),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.shield_outlined, size: 18, color: successInk),
          hgap(8),
          Expanded(
            child: t(
              'We never ask for your recovery phrase or private key.',
              size: 13,
              color: muted,
            ),
          ),
        ],
      ),
    ],
  );
}

/// A value with a button that copies it and says so.
class CopyRow extends StatefulWidget {
  const CopyRow({
    super.key,
    required this.label,
    required this.value,
    this.shown,
  });
  final String label, value;
  final String? shown;

  @override
  State<CopyRow> createState() => _CopyRowState();
}

class _CopyRowState extends State<CopyRow> {
  bool copied = false;

  Future<void> copy() async {
    await Clipboard.setData(ClipboardData(text: widget.value));
    if (mounted) setState(() => copied = true);
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            t(widget.label, size: 12, color: muted),
            t(widget.shown ?? widget.value, weight: FontWeight.w600),
          ],
        ),
      ),
      IconButton(
        tooltip: copied ? 'Copied' : 'Copy ${widget.label.toLowerCase()}',
        onPressed: copy,
        icon: Icon(
          copied ? Icons.check_rounded : Icons.copy_rounded,
          size: 18,
          color: copied ? successInk : accent,
        ),
      ),
    ],
  );
}

class WalletSheet extends StatelessWidget {
  const WalletSheet({
    super.key,
    required this.address,
    required this.balance,
    required this.network,
  });
  final String address, network;

  /// Null when the balance could not be read.
  final String? balance;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: t('Your wallet', size: 20, weight: FontWeight.w700)),
          Icon(
            Icons.circle,
            size: 9,
            color: balance == null ? accent : successInk,
          ),
          hgap(6),
          t(
            balance == null ? 'Balance unavailable' : 'Connected',
            size: 13,
            color: muted,
          ),
        ],
      ),
      gap(16),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: accentSurface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            t('Available balance', size: 13, color: muted),
            gap(4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: t(
                balance == null ? '—' : '$balance AVM',
                size: 28,
                color: accent,
                weight: FontWeight.w800,
              ),
            ),
            if (balance == null) ...[
              gap(4),
              t(
                'Pull down on the main page to try again.',
                size: 13,
                color: muted,
              ),
            ],
          ],
        ),
      ),
      gap(14),
      CopyRow(
        label: 'Wallet address',
        value: address,
        shown: shortAddress(address),
      ),
      gap(6),
      t('Network', size: 12, color: muted),
      t(network, weight: FontWeight.w600),
      gap(20),
      FilledButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Done'),
      ),
      gap(10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: errorInk,
        ),
        onPressed: () => Navigator.pop(context, true),
        icon: const Icon(Icons.link_off_rounded, size: 18),
        label: const Text('Disconnect wallet'),
      ),
    ],
  );
}
