import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'demo_catalog.dart';
import 'store.dart';
import 'style.dart';
import 'wallet.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.store});
  final Store store;

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  static const sections = {
    'orders': 'Orders',
    'customers': 'Customers',
    'configuration': 'Catalogue & pricing',
    'giftCards': 'Gift cards',
    'transactions': 'Blockchain',
    'reports': 'Reports',
    'audit': 'Audit log',
  };
  String section = 'orders', role = '', error = '', notice = '';
  String status = '';
  bool busy = false, pricingOnly = false;
  Json data = {}, network = {}, health = {};
  List<Json> deposits = [];
  String depositCursor = '';
  final wallet = TextEditingController();
  final hash = TextEditingController();
  DateTimeRange period = DateTimeRange(
    start: indiaNow().subtract(const Duration(days: 6)),
    end: indiaNow(),
  );

  @override
  void initState() {
    super.initState();
    run(() async {
      role = (await read('session'))['role'];
      pricingOnly = role == 'finance';
      await load();
    });
  }

  @override
  void dispose() {
    wallet.dispose();
    hash.dispose();
    super.dispose();
  }

  Future<Json> read(String view, [Json params = const {}]) =>
      widget.store.call('adminRead', {'view': view, ...params});

  Future<Json> write(String action, Json data) =>
      widget.store.call('adminWrite', {'action': action, 'data': data});

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
      notice = '';
    });
    try {
      await task();
    } catch (failure) {
      if (mounted) setState(() => error = actionError(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Whole days, midnight to midnight India time, as UTC instants.
  Json get reportRange {
    final from = DateTime.utc(
      period.start.year,
      period.start.month,
      period.start.day,
    );
    final to = DateTime.utc(
      period.end.year,
      period.end.month,
      period.end.day + 1,
    );
    return {
      'from': from.subtract(indiaOffset).millisecondsSinceEpoch,
      'to': to.subtract(indiaOffset).millisecondsSinceEpoch,
    };
  }

  Future<void> load({bool more = false}) async {
    final after = more ? data['after'] : null;
    final view = section == 'transactions' ? 'orders' : section;
    final searchHash = hash.text.trim();
    final searchWallet = wallet.text.trim();
    final next = await read(view, {
      'after': ?after,
      if (section == 'orders' && status.isNotEmpty) 'status': status,
      if (section == 'transactions' && searchHash.isNotEmpty)
        'txHash': searchHash,
      if (section == 'transactions' &&
          searchHash.isEmpty &&
          searchWallet.isNotEmpty)
        'wallet': searchWallet,
      if (section == 'reports') ...reportRange,
      if (section == 'audit') 'pricingOnly': pricingOnly,
    });
    if (!mounted) return;
    if (more) {
      for (final field in ['orders', 'customers', 'audit']) {
        if (next.containsKey(field)) {
          next[field] = [...rows(data[field]), ...rows(next[field])];
        }
      }
    }
    setState(() => data = next);
    if (section == 'configuration' && !more) {
      final result = await read('provider');
      if (mounted) setState(() => health = result);
    }
    if (section == 'transactions' && !more) {
      final unmatched = await read('unmatched');
      if (mounted) {
        setState(() {
          deposits = rows(unmatched['payments']);
          depositCursor = unmatched['after'];
        });
      }
      try {
        final result = await read('transactions', {
          'txHash': searchHash,
          'wallet': searchWallet,
        });
        if (mounted) setState(() => network = result);
      } catch (failure) {
        if (mounted) setState(() => network = {'error': actionError(failure)});
      }
    }
  }

  Future<void> select(String value) async {
    setState(() {
      section = value;
      data = {};
      error = '';
      notice = '';
    });
    if (value != 'giftCards') await run(load);
  }

  bool can(String area) => role == 'admin' || role == area;
  bool canView(String key) => switch (key) {
    'reports' || 'audit' => can('finance'),
    'configuration' ||
    'giftCards' ||
    'transactions' => can('finance') || can('operations'),
    _ => true,
  };

  Future<void> refreshAfter(String action, Json payload) async {
    await write(action, payload);
    await load();
    if (mounted) setState(() => notice = 'Changes saved.');
  }

  Future<void> showOrder(Json order) async {
    final orderState = orderStatus(order);
    final path = 'accounts/${order['user']}/orders/${order['id']}';
    final response = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Order details'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Entries({
              ...orderDetails(order),
              'Customer ID': order['user'] ?? '',
              'Provider product': order['product'] ?? '',
              'Supplier reference': order['providerReference'] ?? '',
              'Fulfillment attempts': '${order['fulfillmentAttempts'] ?? 0}',
            }),
          ),
        ),
        actions: [
          if (can('operations') &&
              orderState == 'manual_review' &&
              order['paidAt'] != null &&
              ![
                'failed',
                'reversal_requested',
              ].contains(order['providerOutcome']))
            TextButton(
              onPressed: () => Navigator.pop(context, 'retry'),
              child: const Text('Retry fulfillment'),
            ),
          if (can('finance') &&
              order['paidAt'] == null &&
              [
                'manual_review',
                'failed',
                'expired',
                'awaiting_payment',
                'payment_detected',
              ].contains(orderState))
            TextButton(
              onPressed: () => Navigator.pop(context, 'reconcile'),
              child: const Text('Reconcile transaction'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (response == 'retry') {
      await run(() => refreshAfter('retry-fulfillment', {'path': path}));
    } else if (response == 'reconcile') {
      final values = await edit(
        'Reconcile transaction',
        {'txHash': order['txHash'] ?? '', 'reason': ''},
        {'txHash': 'Transaction hash', 'reason': 'Reconciliation reason'},
      );
      if (values != null) {
        await run(
          () => refreshAfter('reconcile-payment', {...values, 'path': path}),
        );
      }
    }
  }

  Future<void> showCustomer(Json user) async {
    await run(() async {
      final result = await read('customer', {'uid': user['uid']});
      if (!mounted) return;
      final account = object(result['customer']);
      final selected = await showDialog<String>(
        context: context,
        builder: (context) => _CustomerDetails(
          account: account,
          initial: result,
          read: (after) =>
              read('customer', {'uid': user['uid'], 'after': after}),
          allowChange: role == 'admin' && account['role'] == '',
        ),
      );
      if (selected == null || !mounted) return;
      final values = await edit(
        'Set account to $selected',
        {'reason': ''},
        {'reason': 'Reason'},
      );
      if (values != null) {
        await refreshAfter('customer-status', {
          'uid': user['uid'],
          'status': selected,
          ...values,
        });
      }
    });
  }

  Future<Json?> edit(String title, Json initial, Map<String, String> labels) =>
      showDialog<Json>(
        context: context,
        builder: (_) =>
            _EditFields(title: title, initial: initial, labels: labels),
      );

  Future<void> editConfig(
    String name,
    Map<String, String> labels, {
    Json? initial,
  }) async {
    final values = await edit(
      name == 'pricing'
          ? 'Edit AVM pricing'
          : name == 'provider'
          ? 'Edit provider'
          : 'Edit voucher catalogue',
      initial ?? object(data[name]),
      labels,
    );
    if (values != null) await run(() => refreshAfter('update-$name', values));
  }

  Future<void> export() async {
    await run(() async {
      final result = await read('reports', {...reportRange, 'csv': true});
      await exportCsv(result['csv'], 'avm-pay-orders.csv');
      if (mounted) {
        setState(
          () => notice = kIsWeb
              ? 'CSV exported.'
              : 'CSV copied to the clipboard.',
        );
      }
    });
  }

  Widget orders() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (section == 'orders')
        DropdownButton<String>(
          value: status,
          isExpanded: true,
          onChanged: busy
              ? null
              : (value) {
                  setState(() => status = value!);
                  run(load);
                },
          items: [
            const DropdownMenuItem(
              value: '',
              child: Text('All order statuses'),
            ),
            for (final item in orderLabels.entries)
              DropdownMenuItem(value: item.key, child: Text(item.value)),
          ],
        ),
      if (rows(data['orders']).isEmpty && !busy)
        const Text('No matching orders.'),
      for (final order in rows(data['orders']))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '₹${number(order['value'])} · ${orderLabels[orderStatus(order)]}',
          ),
          subtitle: Text('${order['id']}\n${dateTime(order['created'])}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: busy ? null : () => showOrder(order),
        ),
    ],
  );

  Widget customers() => Column(
    children: [
      for (final user in rows(data['customers']))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            (user['name'] as String).isNotEmpty
                ? user['name']
                : ((user['phone'] as String?) ?? '').isNotEmpty
                ? user['phone']
                : (user['email'] as String).isNotEmpty
                ? user['email']
                : user['uid'],
          ),
          subtitle: Text(
            '${user['status']} · ${user['emailVerified'] == true ? 'Verified email' : 'No verified email'}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: busy ? null : () => showCustomer(user),
        ),
    ],
  );

  Widget configuration() {
    if (data['pricing'] == null) return const SizedBox.shrink();
    final pricing = object(data['pricing']);
    final labels = {
      'pricing': {
        'enabled': 'Accept new redemption orders',
        'source': 'Rate source',
        'rate': 'Manual rate (paise per AVM; 735 = ₹7.35)',
        'feeBps': 'Commission (basis points)',
        'min': 'Minimum voucher amount (₹)',
        'max': 'Maximum voucher amount (₹)',
        'dailyLimit': 'Daily limit per customer (₹, 0 = no limit)',
        'monthlyLimit': 'Monthly limit per customer (₹, 0 = no limit)',
        'quoteMinutes': 'Quote expiry (minutes)',
      },
      'catalog': {
        'enabled': 'Voucher product active',
        'product': 'Supplier product code',
        'country': 'Country code',
        'region': 'Eligibility region',
        'denominations': 'Denominations (₹, comma-separated)',
        'terms': 'Provider-approved terms',
      },
      'provider': {
        'name': 'Provider name',
        'enabled': 'Provider active',
        'checkAvailability': 'Check denomination availability at checkout',
      },
    };
    final config = {'pricing': pricing, 'provider': object(data['provider'])};
    return Column(
      children: [
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Voucher catalogue',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final product in rows(data['catalogs']))
                ExpansionTile(
                  title: Text(product['region']),
                  subtitle: Text(
                    product['enabled'] == true ? 'Active' : 'Inactive',
                  ),
                  children: [
                    Entries({
                      for (final field in labels['catalog']!.entries)
                        field.value: '${product[field.key]}',
                    }),
                    if (can('operations'))
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => editConfig(
                                'catalog',
                                labels['catalog']!,
                                initial: product,
                              ),
                        child: const Text('Edit product'),
                      ),
                  ],
                ),
              if (can('operations'))
                TextButton(
                  onPressed: busy
                      ? null
                      : () => editConfig(
                          'catalog',
                          labels['catalog']!,
                          initial: {
                            'enabled': false,
                            'product': '',
                            'country': 'IN',
                            'region': '',
                            'denominations': [500, 1000],
                            'terms': '',
                          },
                        ),
                  child: const Text('Add regional product'),
                ),
            ],
          ),
        ),
        gap(12),
        for (final name in config.keys) ...[
          box(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(switch (name) {
                  'pricing' => 'AVM conversion and fees',
                  'catalog' => 'Voucher catalogue',
                  _ => 'Voucher provider',
                }, style: Theme.of(context).textTheme.titleLarge),
                Entries({
                  for (final entry in labels[name]!.entries)
                    entry.value: '${config[name]![entry.key]}',
                  if (name == 'provider') ...{
                    'API configured': '${health['configured'] ?? '—'}',
                    'Provider health': '${health['health'] ?? '—'}',
                    if (health['settlementBalancePaise'] != null)
                      'Provider settlement balance':
                          '₹${number(health['settlementBalancePaise'] / 100)}',
                  },
                }),
                if (name == 'pricing' ? can('finance') : can('operations'))
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => editConfig(name, labels[name]!),
                    child: const Text('Edit settings'),
                  ),
              ],
            ),
          ),
          gap(12),
        ],
      ],
    );
  }

  Widget transactions() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextField(
        controller: hash,
        decoration: const InputDecoration(labelText: 'Transaction hash'),
      ),
      TextField(
        controller: wallet,
        decoration: const InputDecoration(labelText: 'Wallet address'),
      ),
      gap(10),
      OutlinedButton(
        onPressed: busy ? null : () => run(load),
        child: const Text('Look up'),
      ),
      gap(12),
      if (network['error'] != null) Text(network['error']),
      if (network['treasury'] != null)
        Entries({
          'Collection wallet': network['treasury'],
          'Collection wallet balance': '${avmQuantity(network['balance'])} AVM',
          'Latest block': '${network['latest']}',
          'Finalized block': '${network['finalized']}',
          'Last scanned block': '${network['scanned']}',
          if (network['lookupBalance'] != null)
            'Searched wallet balance':
                '${avmQuantity(network['lookupBalance'])} AVM',
          if (network['transaction'] != null)
            for (final entry in object(network['transaction']).entries)
              'Transaction ${entry.key}': '${entry.value}',
        }),
      gap(10),
      const Text('Matching orders'),
      orders(),
      const Divider(color: line),
      const Text('Unmatched treasury deposits'),
      if (deposits.isEmpty) const Text('No unmatched deposits.'),
      for (final deposit in deposits)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '${avmQuantity(deposit['units'])} AVM · ${dateTime(deposit['created'])}',
          ),
          subtitle: SelectableText(
            [
              deposit['txHash'],
              deposit['sender'],
              if (deposit['reviewStatus'] == 'reviewed') 'Reviewed',
              if (deposit['reviewNote'] != null) deposit['reviewNote'],
            ].join('\n'),
          ),
          onTap: busy || !can('finance') ? null : () => reviewDeposit(deposit),
          trailing: can('finance') ? const Icon(Icons.chevron_right) : null,
        ),
      if (depositCursor.isNotEmpty)
        TextButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  final next = await read('unmatched', {
                    'after': depositCursor,
                  });
                  if (mounted) {
                    setState(() {
                      deposits.addAll(rows(next['payments']));
                      depositCursor = next['after'];
                    });
                  }
                }),
          child: const Text('Load more deposits'),
        ),
    ],
  );

  Future<void> reviewDeposit(Json deposit) async {
    final reviewed = deposit['reviewStatus'] == 'reviewed';
    final values = await edit(
      reviewed ? 'Reopen deposit review' : 'Review unmatched deposit',
      {'reason': ''},
      {'reason': 'Review note'},
    );
    if (values != null) {
      await run(
        () => refreshAfter('review-deposit', {
          ...values,
          'txHash': deposit['txHash'],
          'status': reviewed ? 'open' : 'reviewed',
        }),
      );
    }
  }

  Widget reports() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final item in {'Daily': 1, 'Weekly': 7, 'Monthly': 30}.entries)
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () {
                      final now = indiaNow();
                      setState(
                        () => period = DateTimeRange(
                          start: now.subtract(Duration(days: item.value - 1)),
                          end: now,
                        ),
                      );
                      run(load);
                    },
              child: Text(item.key),
            ),
          OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    final now = indiaNow();
                    final range = await showDateRangePicker(
                      context: context,
                      firstDate: now.subtract(const Duration(days: 365)),
                      lastDate: now,
                      initialDateRange: period,
                    );
                    if (range != null && mounted) {
                      setState(() => period = range);
                      await run(load);
                    }
                  },
            child: const Text('Date range'),
          ),
          FilledButton.icon(
            onPressed: busy || data.isEmpty ? null : export,
            icon: const Icon(Icons.download_outlined),
            label: Text(kIsWeb ? 'Export CSV' : 'Copy CSV'),
          ),
        ],
      ),
      gap(14),
      Text(
        '${period.start.toIso8601String().substring(0, 10)} to ${period.end.toIso8601String().substring(0, 10)} (IST)',
      ),
      if (data.isNotEmpty)
        Entries({
          'Orders created': '${data['orders']}',
          'AVM payments confirmed': '${data['paid']}',
          'Vouchers issued': '${data['issued']}',
          'Total AVM received': avmQuantity(data['avmUnits']),
          'Transaction value': '₹${number(data['paymentValuePaise'] / 100)}',
          'Voucher face value issued': '₹${number(data['voucherValue'])}',
          'Commissions collected': '₹${number(data['commissionsPaise'] / 100)}',
          'Failed orders': '${data['failed']}',
          'Manual review': '${data['manualReview']}',
          'Fulfillment attempts': '${data['providerAttempts']}',
          'Mean fulfillment time':
              '${number(data['meanFulfillmentMs'] ~/ 1000)} seconds',
        }),
    ],
  );

  Widget audit() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Conversion and fee changes'),
        value: pricingOnly,
        onChanged: busy || role == 'finance'
            ? null
            : (value) {
                setState(() => pricingOnly = value);
                run(load);
              },
      ),
      for (final entry in rows(data['audit']))
        ExpansionTile(
          title: Text('${entry['action']} · ${dateTime(entry['created'])}'),
          subtitle: Text(entry['target']),
          children: [
            ListTile(title: SelectableText('Actor: ${entry['actor']}')),
            ListTile(
              title: SelectableText(
                const JsonEncoder.withIndent('  ').convert(entry['details']),
              ),
            ),
          ],
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('AVM bazaar Administration'),
      actions: [
        IconButton(
          onPressed: busy || role.isEmpty || section == 'giftCards'
              ? null
              : () => run(load),
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
        ),
      ],
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1050),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (role.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in sections.entries.where(
                        (item) => canView(item.key),
                      ))
                        ChoiceChip(
                          label: Text(item.value),
                          selected: item.key == section,
                          onSelected: busy ? null : (_) => select(item.key),
                        ),
                    ],
                  ),
                gap(16),
                if (busy) const LinearProgressIndicator(),
                if (error.isNotEmpty)
                  Padding(padding: const EdgeInsets.all(8), child: Text(error)),
                if (notice.isNotEmpty) Text(notice),
                if (role.isNotEmpty)
                  box(switch (section) {
                    'customers' => customers(),
                    'configuration' => configuration(),
                    'giftCards' => const _GiftCardCatalogue(),
                    'transactions' => transactions(),
                    'reports' => reports(),
                    'audit' => audit(),
                    _ => orders(),
                  }),
                if ((data['after'] as String? ?? '').isNotEmpty)
                  TextButton(
                    onPressed: busy ? null : () => run(() => load(more: true)),
                    child: const Text('Load more'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _GiftCardCatalogue extends StatefulWidget {
  const _GiftCardCatalogue();

  @override
  State<_GiftCardCatalogue> createState() => _GiftCardCatalogueState();
}

class _GiftCardCatalogueState extends State<_GiftCardCatalogue> {
  static const pageSize = 24;
  String query = '';
  int limit = pageSize;

  @override
  Widget build(BuildContext context) {
    final matches = demoGiftCards
        .where((card) => card.brand.toLowerCase().contains(query))
        .toList();
    final visible = matches.take(limit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Demo gift card catalogue',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        gap(12),
        TextField(
          decoration: const InputDecoration(
            labelText: 'Search gift cards',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (value) => setState(() {
            query = value.trim().toLowerCase();
            limit = pageSize;
          }),
        ),
        gap(12),
        if (matches.isEmpty)
          const Text('No matching gift cards.')
        else
          Text('Showing ${visible.length} of ${matches.length} gift cards'),
        for (final card in visible)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: tileIcon(card.icon),
            title: Text(card.brand),
            subtitle: Text(
              'Sample amounts · ${card.amounts.map((amount) => '₹${number(amount)}').join(', ')}',
            ),
          ),
        if (matches.length > limit)
          TextButton(
            onPressed: () => setState(() => limit += pageSize),
            child: const Text('Show more gift cards'),
          ),
      ],
    );
  }
}

String avmQuantity(Object? value) {
  final units = BigInt.tryParse('$value') ?? BigInt.zero;
  final scale = BigInt.from(1000000);
  final fraction = (units % scale)
      .toString()
      .padLeft(6, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return '${units ~/ scale}${fraction.isEmpty ? '' : '.$fraction'}';
}

class _CustomerDetails extends StatefulWidget {
  const _CustomerDetails({
    required this.account,
    required this.initial,
    required this.read,
    required this.allowChange,
  });
  final Json account;
  final Json initial;
  final Future<Json> Function(String) read;
  final bool allowChange;
  @override
  State<_CustomerDetails> createState() => _CustomerDetailsState();
}

class _CustomerDetailsState extends State<_CustomerDetails> {
  late final orders = rows(widget.initial['orders']);
  bool busy = false;
  late bool more = widget.initial['more'];
  String error = '';

  Future<void> loadMore() async {
    setState(() => busy = true);
    try {
      final result = await widget.read(orders.last['id']);
      if (mounted) {
        setState(() {
          orders.addAll(rows(result['orders']));
          more = result['more'];
          error = '';
        });
      }
    } catch (failure) {
      if (mounted) setState(() => error = actionError(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    return AlertDialog(
      title: const Text('Customer details'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Entries({
                'Customer ID': account['uid'],
                'Name': account['name'],
                'Mobile number': account['phone'] ?? '',
                'Email': account['email'],
                'Email verified': '${account['emailVerified']}',
                'Account status': account['status'],
                'Created': textDateTime(account['createdAt']),
                'Last sign-in': textDateTime(account['lastSignIn']),
                'Wallet': account['address'],
              }),
              const Divider(color: line),
              const Text('Customer orders'),
              if (orders.isEmpty) const Text('No orders.'),
              for (final order in orders)
                ExpansionTile(
                  title: Text(
                    '₹${number(order['value'])} · ${orderLabels[orderStatus(order)]}',
                  ),
                  children: [Entries(orderDetails(order))],
                ),
              if (more)
                TextButton(
                  onPressed: busy ? null : loadMore,
                  child: const Text('Load more'),
                ),
              if (error.isNotEmpty) Text(error),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.allowChange)
          for (final status in ['active', 'restricted', 'disabled'])
            if (status != account['status'])
              TextButton(
                onPressed: () => Navigator.pop(context, status),
                child: Text(switch (status) {
                  'active' => 'Activate',
                  'restricted' => 'Restrict',
                  _ => 'Deactivate',
                }),
              ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _EditFields extends StatefulWidget {
  const _EditFields({
    required this.title,
    required this.initial,
    required this.labels,
  });
  final String title;
  final Json initial;
  final Map<String, String> labels;

  @override
  State<_EditFields> createState() => _EditFieldsState();
}

class _EditFieldsState extends State<_EditFields> {
  final form = GlobalKey<FormState>();
  late final Json fields = Map.of(widget.initial);

  void save() {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    Navigator.pop(context, fields);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in widget.labels.entries)
                if (fields[item.key] is bool)
                  SwitchListTile(
                    title: Text(item.value),
                    value: fields[item.key],
                    onChanged: (value) =>
                        setState(() => fields[item.key] = value),
                  )
                else if (item.key == 'source')
                  DropdownButtonFormField<String>(
                    initialValue:
                        const ['manual', 'coinbuyz'].contains(fields[item.key])
                        ? fields[item.key]
                        : null,
                    items: const [
                      DropdownMenuItem(
                        value: 'manual',
                        child: Text('Manual rate'),
                      ),
                      DropdownMenuItem(
                        value: 'coinbuyz',
                        child: Text('Live from coinbuyz.exchange'),
                      ),
                    ],
                    onChanged: (value) => fields[item.key] = value,
                    validator: (value) =>
                        value == null ? 'Choose a rate source.' : null,
                    decoration: InputDecoration(labelText: item.value),
                  )
                else
                  TextFormField(
                    initialValue: fields[item.key] is List
                        ? (fields[item.key] as List).join(', ')
                        : '${fields[item.key] ?? ''}',
                    decoration: InputDecoration(labelText: item.value),
                    maxLines: item.key == 'terms' ? 4 : 1,
                    keyboardType: fields[item.key] is int
                        ? TextInputType.number
                        : TextInputType.text,
                    validator: (text) {
                      final value = text!.trim();
                      if (fields[item.key] is int &&
                          int.tryParse(value) == null) {
                        return 'Enter a whole number.';
                      }
                      if (fields[item.key] is List &&
                          value
                              .split(',')
                              .any(
                                (part) => int.tryParse(part.trim()) == null,
                              )) {
                        return 'Enter whole numbers separated by commas.';
                      }
                      return null;
                    },
                    onSaved: (text) {
                      final value = text!.trim();
                      fields[item.key] = switch (fields[item.key]) {
                        int _ => int.parse(value),
                        List _ =>
                          value
                              .split(',')
                              .map((part) => int.parse(part.trim()))
                              .toList(),
                        _ => value,
                      };
                    },
                  ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: save, child: const Text('Save')),
    ],
  );
}
