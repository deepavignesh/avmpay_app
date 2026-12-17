import 'package:flutter/material.dart';

import 'orders.dart' show AmountRow;
import 'store.dart';
import 'style.dart';
import 'wallet_sheets.dart' show CopyRow, appSheet;

String _avm(int units) => number(units / 1000000);

const _filters = {
  '': 'All',
  'deposit': 'Added',
  'purchase': 'Spent',
  'refund': 'Refunds',
};

String _title(Json row) {
  final card = row['value'] == null
      ? null
      : '₹${number(row['value'])} ${row['region']}';
  return switch (row['type']) {
    'deposit' => 'AVM added',
    'purchase' => card ?? 'Voucher bought',
    _ => card == null ? 'Refund' : 'Refund, $card',
  };
}

String _amount(Json row) =>
    '${row['type'] == 'purchase' ? '−' : '+'}${_avm(row['units'])}';

/// Everything about one movement, with references that can be copied.
Future<void> _showMovement(BuildContext context, Json row) => appSheet<void>(
  context,
  Builder(
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _title(row),
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, fontSize: 15),
        ),
        gap(6),
        Text(
          '${_amount(row)} AVM',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: row['type'] == 'purchase' ? ink : successInk,
          ),
        ),
        gap(18),
        AmountRow('Date', dateTime(row['created'])),
        if (row['after'] != null)
          AmountRow('Balance after', '${_avm(row['after'])} AVM'),
        gap(8),
        if ('${row['order'] ?? ''}'.isNotEmpty)
          CopyRow(label: 'Order reference', value: row['order']),
        if ('${row['txHash'] ?? ''}'.isNotEmpty)
          CopyRow(label: 'Transaction hash', value: row['txHash']),
        gap(16),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    ),
  ),
);

/// The customer's AVM bazaar balance and a table of everything that changed it.
class BalancePage extends StatefulWidget {
  const BalancePage({super.key, required this.load});

  /// Loads one page of movements, newest first. An empty type means all of them.
  final Future<Json> Function(int page, String type) load;

  @override
  State<BalancePage> createState() => _BalancePageState();
}

class _BalancePageState extends State<BalancePage> {
  Json? latest;
  List<Json> entries = [];
  int page = 0;
  bool busy = false, failed = false;
  String type = '';

  void choose(String next) {
    if (next == type) return;
    setState(() => type = next);
    more(restart: true);
  }

  @override
  void initState() {
    super.initState();
    more(restart: true);
  }

  Future<void> more({bool restart = false}) async {
    // A new filter starts again at once. Only the answer for the filter still chosen is used.
    if (busy && !restart) return;
    final wanted = type;
    setState(() => busy = true);
    try {
      final next = restart ? 1 : page + 1;
      final data = await widget.load(next, wanted);
      if (!mounted || wanted != type) return;
      setState(() {
        latest = data;
        page = next;
        // A movement made since the last page was loaded shifts the rest down.
        final known = {
          if (!restart)
            for (final row in entries) row['id'],
        };
        entries = [
          if (!restart) ...entries,
          ...rows(data['entries']).where((row) => !known.contains(row['id'])),
        ];
        failed = false;
      });
    } catch (_) {
      if (mounted && wanted == type) setState(() => failed = true);
    } finally {
      if (mounted && wanted == type) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = latest;
    return Scaffold(
      appBar: AppBar(
        title: const Text('AVM bazaar balance'),
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: accent,
          onRefresh: () => more(restart: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(18),
            children: [
              if (data == null && !failed)
                const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(
                    child: CircularProgressIndicator(color: accent),
                  ),
                ),
              if (failed) ...[
                t(
                  'Could not load your balance. Check your connection and try again.',
                  color: errorInk,
                ),
                gap(12),
                OutlinedButton(
                  onPressed: busy ? null : () => more(restart: page == 0),
                  child: const Text('Try again'),
                ),
                gap(18),
              ],
              if (data != null) ...[
                _Total(data),
                gap(18),
                t('History', size: 17, weight: FontWeight.w700),
                gap(10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final MapEntry(:key, :value) in _filters.entries)
                      ChoiceChip(
                        label: Text(value),
                        labelStyle: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: type == key ? accent : ink,
                        ),
                        showCheckmark: false,
                        selected: type == key,
                        backgroundColor: surface,
                        selectedColor: accentSurface,
                        side: BorderSide(color: type == key ? accent : line),
                        onSelected: (_) => choose(key),
                      ),
                  ],
                ),
                gap(10),
                if (busy && entries.isEmpty)
                  const Center(child: CircularProgressIndicator(color: accent))
                else if (entries.isEmpty)
                  t(
                    type.isNotEmpty ? 'Nothing here yet.' : 'Nothing here yet. AVM you add and vouchers you buy will show here.',
                    color: muted,
                    height: 1.4,
                  )
                else
                  _Movements(entries),
                if (entries.length < (data['page']['total'] as int)) ...[
                  gap(14),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: busy ? null : more,
                    child: Text(busy ? 'Loading…' : 'Show more'),
                  ),
                ],
                gap(14),
                t(
                  'Tap a row for details. Amounts are in AVM. Times are in IST.',
                  size: 12,
                  color: muted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total(this.data);
  final Json data;

  @override
  Widget build(BuildContext context) {
    final balance = data['balance'] as Map?;
    final totals = data['totals'] as Map;
    final incoming = (balance?['incoming'] ?? 0) as int;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: accentSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          t('Available', size: 13, color: muted),
          gap(2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: t(
              '${_avm((balance?['units'] ?? 0) as int)} AVM',
              size: 30,
              color: accent,
              weight: FontWeight.w800,
            ),
          ),
          if (incoming > 0) ...[
            gap(2),
            t('${_avm(incoming)} AVM on its way', size: 13, color: muted),
          ],
          gap(14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, key) in const [
                ('Added', 'deposited'),
                ('Spent', 'spent'),
                ('Refunded', 'refunded'),
              ])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      t(label, size: 12, color: muted),
                      gap(2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: t(
                          _avm(totals[key] as int),
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Movements extends StatelessWidget {
  const _Movements(this.entries);
  final List<Json> entries;

  @override
  Widget build(BuildContext context) {
    Widget cell(Widget child, {bool right = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      child: Align(
        alignment: right ? Alignment.centerRight : Alignment.centerLeft,
        child: child,
      ),
    );
    Widget amount(String text, {Color color = ink}) => cell(
      FittedBox(
        fit: BoxFit.scaleDown,
        child: t(text, size: 13, color: color, weight: FontWeight.w700),
      ),
      right: true,
    );
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Table(
        border: TableBorder.all(
          color: line,
          borderRadius: BorderRadius.circular(12),
        ),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        columnWidths: const {
          0: FlexColumnWidth(1.7),
          1: FlexColumnWidth(),
          2: FlexColumnWidth(),
        },
        children: [
          TableRow(
            decoration: const BoxDecoration(color: raisedSurface),
            children: [
              for (final (i, title) in const [
                'Details',
                'Amount',
                'Balance',
              ].indexed)
                cell(
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: t(
                      title,
                      size: 12,
                      color: muted,
                      weight: FontWeight.w600,
                    ),
                  ),
                  right: i > 0,
                ),
            ],
          ),
          for (final row in entries)
            TableRow(
              children: [
                for (final child in [
                  cell(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        t(_title(row), weight: FontWeight.w600),
                        gap(2),
                        t(
                          dateTime(row['created']).replaceFirst(' IST', ''),
                          size: 11,
                          color: muted,
                        ),
                      ],
                    ),
                  ),
                  amount(
                    _amount(row),
                    color: row['type'] == 'purchase' ? ink : successInk,
                  ),
                  amount(row['after'] == null ? '—' : _avm(row['after'])),
                ])
                  TableRowInkWell(
                    onTap: () => _showMovement(context, row),
                    child: child,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
