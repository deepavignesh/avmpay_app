import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:http/http.dart' show ClientException;

import 'api_client.dart' if (dart.library.js_interop) 'api_client_web.dart';
import 'demo_catalog.dart';
import 'wallet.dart' show WalletLink;

import 'package:shared_preferences/shared_preferences.dart';

const live = bool.fromEnvironment(
  'LIVE_AVM',
  defaultValue: kReleaseMode && !kIsWeb,
);
const _server = String.fromEnvironment('AVM_API_URL');
const _productionServer = 'https://api.avmbazaar.in';
const _storage = FlutterSecureStorage();
const _sessionKey = 'avmbazaar.session.v1';

class ApiException implements Exception {
  const ApiException(this.code, this.message);
  final String code;
  final String message;
}

typedef Json = Map<String, dynamic>;
Json object(Object? value) => Map<String, dynamic>.from(value as Map);
List<Json> rows(Object? value) => (value as List? ?? []).map(object).toList();

const orderLabels = {
  'order_created': 'Order Created',
  'awaiting_payment': 'Awaiting Payment',
  'payment_detected': 'Payment Detected',
  'payment_confirmed': 'Payment Confirmed',
  'voucher_processing': 'Voucher Processing',
  'voucher_issued': 'Voucher Issued',
  'completed': 'Completed',
  'failed': 'Failed',
  'expired': 'Expired',
  'manual_review': 'Manual Review',
};
String orderStatus(Json order) => switch (order['status']) {
  'quoted' => 'awaiting_payment',
  'confirmed' => 'payment_confirmed',
  'issued' => 'voucher_issued',
  final String status => status,
  _ => '',
};
bool issuedVoucher(Json order) =>
    ['voucher_issued', 'completed'].contains(orderStatus(order));

/// A UTC instant as India time, whatever the phone's own time zone is.
DateTime indiaTime(int milliseconds) => DateTime.fromMillisecondsSinceEpoch(
  milliseconds,
  isUtc: true,
).add(indiaOffset);
const indiaOffset = Duration(hours: 5, minutes: 30);
DateTime indiaNow() => indiaTime(DateTime.now().millisecondsSinceEpoch);

/// 15 Dec 2026, 7:55 PM IST
String dateTime(Object? value) {
  if (value is! int || value == 0) return '—';
  final date = indiaTime(value);
  const months = 'JanFebMarAprMayJunJulAugSepOctNovDec';
  final month = months.substring(date.month * 3 - 3, date.month * 3);
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  return '${date.day} $month ${date.year}, $hour:$minute ${date.hour < 12 ? 'AM' : 'PM'} IST';
}

/// A time the backend sends as UTC text, such as 2026-12-15T14:25:00.000Z, in IST, or '—'.
String textDateTime(Object? text) =>
    dateTime(DateTime.tryParse('${text ?? ''}')?.millisecondsSinceEpoch);

/// 15 Dec 2026
String dateOnly(Object? value) => dateTime(value).split(',').first;

/// 7:55 PM IST
String timeOnly(Object? value) => dateTime(value).split(', ').last;

String number(num value) {
  final parts = value
      .toStringAsFixed(
        value == value.round()
            ? 0
            : value == num.parse(value.toStringAsFixed(2))
            ? 2
            : 6,
      )
      .split('.');
  parts[0] = parts[0].replaceAllMapped(
    RegExp(r'(\d)(?=(\d\d\d)+(?!\d))'),
    (m) => '${m[1]},',
  );
  return parts.join('.');
}

String newId() => List.generate(
  16,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();

// Product images are only loaded from Cloudinary, where the admin portal uploads them.
String productImage(Json product) {
  final image = product['image'];
  return image is String && image.startsWith('https://res.cloudinary.com/')
      ? image
      : '';
}

/// Whether none of a product's listed values has a voucher code left.
bool soldOut(Json product) {
  final listed = product['listedValues'] as List;
  final empty = (product['outOfStock'] as List?) ?? const [];
  return listed.isNotEmpty && listed.every(empty.contains);
}

/// Codes left to buy for each listed value of a product sold from own stock.
/// Empty for supplier products, whose quantity is not known.
Map<int, int> stockLeft(Json product) {
  final stock = product['stock'];
  if (stock is! Map) return const {};
  return {
    for (final entry in stock.entries)
      if (int.tryParse('${entry.key}') != null && entry.value is int)
        int.parse('${entry.key}'): entry.value as int,
  };
}

/// Codes left across all of a product's listed values, or null when unknown.
int? stockTotal(Json product) {
  final left = stockLeft(product);
  return left.isEmpty ? null : left.values.fold<int>(0, (sum, n) => sum + n);
}

class Store {
  bool connected = false, more = false, walletUnavailable = false;
  int balance = 0, rate = 2500, feeBps = 100;
  List<int> available = amazonDemo.amounts, listed = amazonDemo.amounts;

  /// Listed values with no voucher codes left in the admin portal's stock.
  List<int> outOfStock = [];

  /// Codes left to buy for each value of the chosen product; empty when unknown.
  Map<int, int> left = {};
  DemoGiftCard demoCard = amazonDemo;
  String address = '', walletMode = '', unavailable = '', terms = '';
  String voucherValidity = '', redemptionInstructions = '';

  /// The AVM bazaar balance, filled by sending AVM to the customer's own deposit address.
  /// [depositsOpen] says whether AVM can be added now. An earlier balance can be spent either way.
  bool depositsOpen = false;
  int deposited = 0, incoming = 0;
  bool get usesDeposits => depositsOpen || deposited > 0;
  void setDeposit(Json? data) {
    deposited = data?['units'] ?? 0;
    incoming = data?['incoming'] ?? 0;
  }

  /// Why the AVM bazaar balance cannot pay for [value], or empty when it can.
  String balanceReason(int value) {
    if (uid == null) return 'Sign in and add AVM to buy.';
    final missing = units(value) - deposited;
    if (missing <= 0) return '';
    return 'Add ${number(missing / 1000000)} AVM to your AVM bazaar balance to buy this voucher.';
  }

  String region = 'Amazon India', country = 'IN', product = 'amazon-in';
  List<Json> products = [];

  /// The chosen live product's image address, or empty for the built-in artwork.
  String image = '';
  String imageFor(Json order) {
    for (final product in products) {
      if (product['region'] == order['region']) return productImage(product);
    }
    return '';
  }

  // Purchase limits in rupees, set in the admin portal. 0 means no limit, and a null
  // allowance means signed out or unlimited.
  int minOrder = 0, maxOrder = 0, dailyLimit = 0, monthlyLimit = 0;
  int? dailyLeft, monthlyLeft;

  /// Why [value] cannot be bought under the limits, or empty when it can.
  /// The backend checks again when the order is placed.
  String limitReason(int value) {
    if (value < minOrder) {
      return 'The minimum purchase is ₹${number(minOrder)} per order.';
    }
    if (maxOrder > 0 && value > maxOrder) {
      return 'The maximum purchase is ₹${number(maxOrder)} per order.';
    }
    for (final (period, limit, left, again) in [
      ('daily', dailyLimit, dailyLeft, 'today'),
      ('monthly', monthlyLimit, monthlyLeft, 'this month'),
    ]) {
      if (left != null && value > left) {
        return 'Your $period purchase limit is ₹${number(limit)}. ${left == 0 ? 'You have reached it; try again ${period == 'daily' ? 'tomorrow' : 'next month'}.' : 'You can buy up to ₹${number(left)} more $again.'}';
      }
    }
    return '';
  }

  bool canBuy(int value) =>
      available.contains(value) && limitReason(value).isEmpty;

  /// Why [value] cannot be bought right now, or empty when it can.
  String buyReason(int value) {
    if (canBuy(value)) return '';
    if (outOfStock.contains(value)) return 'Out of stock';
    final limit = limitReason(value);
    if (limit.isNotEmpty) return limit;
    return unavailable.isNotEmpty
        ? unavailable
        : 'This value is unavailable right now.';
  }

  /// Why the customer's wallet cannot pay for [value], or empty when it can.
  String walletReason(int value, WalletLink link) {
    if (!connected) {
      return address.isEmpty
          ? 'Connect your wallet to buy.'
          : 'Your wallet balance could not be read. Pull down to try again.';
    }
    final missing = units(value) - balance;
    return switch (link) {
      WalletLink.none => 'Reconnect your wallet to buy.',
      WalletLink.checking => 'Checking your wallet…',
      WalletLink.otherNetwork =>
        'Your wallet is on another network. Switch to AVM to buy.',
      WalletLink.ready =>
        missing <= 0
            ? ''
            : 'Your wallet needs ${number(missing / 1000000)} more AVM for this voucher${live ? ', plus a little for the network fee' : ''}.',
    };
  }

  /// While nothing is on sale, listed values can still be chosen to see their price.
  bool canSelect(int value) =>
      canBuy(value) ||
      (available.isEmpty &&
          listed.contains(value) &&
          !outOfStock.contains(value) &&
          limitReason(value).isEmpty);

  /// The limits that apply, for showing beside the voucher values.
  Map<String, String> get limits => {
    if (maxOrder > 0)
      'Per order': '₹${number(minOrder)} to ₹${number(maxOrder)}',
    for (final (name, limit, left) in [
      ('Daily limit', dailyLimit, dailyLeft),
      ('Monthly limit', monthlyLimit, monthlyLeft),
    ])
      if (limit > 0)
        name: left == null
            ? '₹${number(limit)}'
            : '₹${number(left)} left of ₹${number(limit)}',
  };
  bool walletSignIn = false;

  /// Whether the backend can send WhatsApp sign-in codes.
  bool phoneSignIn = true;
  Json? network, walletNetwork;
  List<Json> orders = [];
  String? uid;
  String? _nativeSession;
  final _client = createApiClient();
  void close() => _client.close();

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Uri endpoint(String action) {
    final origin = _server.isNotEmpty
        ? Uri.parse(_server)
        : kIsWeb
        ? Uri.parse(Uri.base.origin)
        : Uri.parse(_productionServer);
    final local = ['localhost', '127.0.0.1', '10.0.2.2'].contains(origin.host);
    if (origin.scheme != 'https' && !(local && origin.scheme == 'http')) {
      throw const ApiException(
        'configuration',
        'The AVM bazaar API requires an HTTPS origin.',
      );
    }
    return origin.resolve('/api/$action');
  }

  Future<Json> call(String name, [Json? data]) async {
    final response = await _client
        .post(
          endpoint(name),
          headers: {
            'Content-Type': 'application/json',
            'X-AVM-Client': kIsWeb ? 'web' : 'native',
            if (_nativeSession != null)
              'Authorization': 'Bearer $_nativeSession',
          },
          body: jsonEncode(data ?? const {}),
        )
        .timeout(const Duration(seconds: 30));
    final Json payload;
    try {
      payload = object(jsonDecode(response.body));
    } on FormatException {
      throw const ApiException(
        'unavailable',
        'The AVM bazaar API did not return a valid response.',
      );
    }
    if (response.statusCode >= 400) {
      final error = payload['error'];
      if (error is! Map) {
        throw const ApiException(
          'unavailable',
          'The AVM bazaar API is unavailable.',
        );
      }
      throw ApiException(
        error['code'] ?? 'internal',
        error['message'] ?? 'The request failed.',
      );
    }
    return payload;
  }

  /// Like [call], but tries again when the connection or the server drops out. Only for requests the
  /// backend answers the same way twice, such as an order with its own request id.
  Future<Json> callAgain(String name, [Json? data]) async {
    final clock = Stopwatch()..start();
    for (var tries = 1; ; tries++) {
      try {
        return await call(name, data);
      } catch (error) {
        if (!connectionLost(error) ||
            tries == 3 ||
            clock.elapsed > const Duration(seconds: 20)) {
          rethrow;
        }
        await Future<void>.delayed(Duration(seconds: tries));
      }
    }
  }

  Future<void> useSession(Json payload) async {
    uid = payload['uid'];
    if (!kIsWeb) {
      _nativeSession = payload['sessionToken'];
      await _storage.write(key: _sessionKey, value: _nativeSession);
    }
  }

  Future<void> signIn(String email, String password) async =>
      useSession(await call('login', {'email': email, 'password': password}));

  /// Sends a sign-in code to the mobile number on WhatsApp.
  Future<void> requestOtp(String phone) async =>
      call('requestOtp', {'phone': phone});

  /// Signs in with the WhatsApp code, creating the account the first time.
  Future<void> verifyOtp(String phone, String code) async =>
      useSession(await call('verifyOtp', {'phone': phone, 'code': code}));

  Future<void> endSession({bool all = false}) async {
    await call(all ? 'endSessions' : 'logout');
    await forgetSession();
  }

  Future<void> forgetSession() async {
    uid = null;
    _nativeSession = null;
    clearSession();
    if (!kIsWeb) await _storage.delete(key: _sessionKey);
  }

  Future<void> init() async {
    if (live) {
      if (!kIsWeb) _nativeSession = await _storage.read(key: _sessionKey);
      try {
        uid = (await call('profile'))['uid'];
      } on ApiException catch (error) {
        if (error.code != 'unauthenticated') rethrow;
        await forgetSession();
      }
      await refresh();
    } else {
      final raw = (await _prefs).getString('demo.v1');
      if (raw != null) {
        final data = jsonDecode(raw);
        connected = data['connected'];
        balance = data['balance'];
        orders = List<Json>.from(data['orders']);
      }
    }
  }

  Future<void>? _refreshing;

  /// Updates prices, balances and orders. One update runs at a time, so an older answer never replaces a
  /// newer one.
  Future<void> refresh() {
    final before = _refreshing;
    return _refreshing = () async {
      try {
        await before;
      } catch (_) {
        // Reported to whoever asked for it.
      }
      await _refresh();
    }();
  }

  Future<void> _refresh() async {
    if (!live) return;
    final owner = uid;
    final [config, data] = await Future.wait<Json?>([
      call('pricing'),
      if (owner == null)
        Future.value()
      else
        retryPendingPayments().then((_) => call('dashboard')),
    ]);
    config!;
    rate = config['rate'];
    feeBps = config['feeBps'];
    minOrder = config['min'] ?? 0;
    maxOrder = config['max'] ?? 0;
    dailyLimit = config['dailyLimit'] ?? 0;
    monthlyLimit = config['monthlyLimit'] ?? 0;
    products = rows(config['products']);
    if (products.isEmpty) {
      available = [];
      listed = [];
      outOfStock = [];
      left = {};
      unavailable = 'Voucher sales are currently unavailable.';
      terms = '';
      voucherValidity = '';
      redemptionInstructions = '';
      image = '';
    } else {
      chooseProduct(
        products.any((item) => item['id'] == product)
            ? product
            : products.first['id'],
      );
    }
    walletSignIn = config['walletSignIn'];
    phoneSignIn = config['phoneSignIn'] ?? true;
    depositsOpen = config['deposits'] == true;
    network = config['network'] == null ? null : object(config['network']);
    walletNetwork = config['walletNetwork'] == null
        ? network
        : object(config['walletNetwork']);
    if (uid == null) clearSession();
    // The customer may have signed in or out meanwhile.
    if (data == null || uid != owner) return;
    connected = data['connected'];
    dailyLeft = data['dailyLeft'];
    monthlyLeft = data['monthlyLeft'];
    walletUnavailable = data['walletUnavailable'];
    setDeposit(data['deposit'] == null ? null : object(data['deposit']));
    final units = BigInt.parse(data['balance'].toString());
    final safeLimit = BigInt.from(9007199254740991);
    balance = units > safeLimit ? safeLimit.toInt() : units.toInt();
    address = data['address'];
    walletMode = data['mode'] ?? '';
    final latest = rows(data['orders']);
    // Keep the older orders already loaded, if they still follow on from the latest ones.
    final end = latest.isEmpty
        ? -1
        : orders.indexWhere((order) => order['id'] == latest.last['id']);
    if (end >= 0 && end < orders.length - 1) {
      latest.addAll(orders.skip(end + 1));
    } else {
      more = data['more'];
    }
    orders = latest;
  }

  void clearSession() {
    connected = false;
    balance = 0;
    address = '';
    walletMode = '';
    orders = [];
    more = false;
    dailyLeft = monthlyLeft = null;
    setDeposit(null);
    walletUnavailable = false;
  }

  void chooseDemoCard(DemoGiftCard card) {
    demoCard = card;
    available = listed = card.amounts;
    left = {};
  }

  void chooseProduct(String id) {
    final selected = products.firstWhere((entry) => entry['id'] == id);
    product = id;
    available = List<int>.from(selected['values']);
    listed = List<int>.from(selected['listedValues']);
    outOfStock = List<int>.from(selected['outOfStock'] ?? const []);
    left = stockLeft(selected);
    region = selected['region'];
    country = selected['country'];
    terms = selected['terms'];
    voucherValidity = selected['validity'] ?? '';
    redemptionInstructions = selected['redemptionInstructions'] ?? '';
    unavailable = selected['reason'];
    image = productImage(selected);
  }

  Future<void> trackPayment(String id, String txHash) async {
    final prefs = await _prefs;
    final key = 'payment.$uid.$id';
    await prefs.setString(key, txHash);
    await call('submitPayment', {'id': id, 'txHash': txHash});
    await prefs.remove(key);
  }

  Future<void> retryPendingPayments() async {
    final prefs = await _prefs;
    final prefix = 'payment.$uid.';
    for (final key in prefs.getKeys().where((key) => key.startsWith(prefix))) {
      try {
        await call('submitPayment', {
          'id': key.substring(prefix.length),
          'txHash': prefs.getString(key),
        });
        await prefs.remove(key);
      } on ApiException catch (error) {
        if ([
          'failed-precondition',
          'not-found',
          'invalid-argument',
        ].contains(error.code)) {
          await prefs.remove(key);
        }
      }
    }
  }

  /// Loads older orders until one that [shown] accepts, so tapping the button always shows something new.
  Future<void> loadMore([bool Function(Json order)? shown]) async {
    while (live && more && orders.isNotEmpty) {
      final data = await call('olderOrders', {'after': orders.last['id']});
      final known = {for (final order in orders) order['id']};
      final older = rows(data['orders'])
          .where((order) => !known.contains(order['id']))
          .toList();
      orders.addAll(older);
      more = data['more'];
      if (shown == null || older.isEmpty || older.any(shown)) return;
    }
  }

  Future<void> save() async {
    final saved = await (await _prefs).setString(
      'demo.v1',
      jsonEncode({
        'connected': connected,
        'balance': balance,
        'orders': orders,
      }),
    );
    if (!saved) throw StateError('Could not save demo order.');
  }

  int fee(int value) => (value * feeBps + 99) ~/ 100; // paise, rounded up
  int units(int value) =>
      ((value * 100 + fee(value)) * 1000000 + rate - 1) ~/ rate;
  Future<void> connectDemo() async {
    if (!connected && orders.isEmpty && balance == 0) balance = 1000000000;
    connected = true;
    await save();
  }

  Future<Json> demoPurchase(int value) async {
    if (live ||
        !connected ||
        !demoCard.amounts.contains(value) ||
        units(value) > balance) {
      throw StateError('Insufficient demo balance.');
    }
    final id = newId();
    final order = {
      'id': id,
      'value': value,
      'product': demoCard.id,
      'brand': demoCard.brand,
      'status': 'issued',
      'created': DateTime.now().millisecondsSinceEpoch,
      'code': 'DEMO-${id.substring(0, 12).toUpperCase()}',
      'units': units(value),
    };
    final previousBalance = balance;
    balance -= units(value);
    orders.insert(0, order);
    try {
      await save();
    } catch (_) {
      orders.removeAt(0);
      balance = previousBalance;
      rethrow;
    }
    return order;
  }
}

/// Whether the order is paid from the AVM bazaar balance instead of a connected wallet.
bool fromBalance(Json order) => order['walletMode'] == 'balance';

String voucherBrand(Json order) =>
    (order['brand'] as String?) ?? (order['region'] as String?) ?? 'Amazon';

Map<String, String> orderDetails(Json order) => {
  if (order['brand'] != null || order['region'] != null)
    'Brand or product': voucherBrand(order),
  'Order reference': order['id'] ?? '—',
  'Status': orderLabels[orderStatus(order)] ?? orderStatus(order),
  'Voucher value': '₹${number(order['value'])}',
  'Order date and time': dateTime(order['created']),
  if (order['rate'] != null)
    'Quoted rate': '₹${number(order['rate'] / 100)} per AVM',
  if (order['fee'] != null) 'Platform fee': '₹${number(order['fee'] / 100)}',
  if (order['units'] != null)
    order['paidAt'] != null || issuedVoucher(order) ? 'AVM paid' : 'Quoted AVM':
        '${number(order['units'] / 1000000)} AVM',
  if (order['sender'] != null && !fromBalance(order))
    'Wallet address': order['sender'],
  if (order['txHash'] != null) 'Transaction hash': order['txHash'],
  if (order['confirmations'] != null)
    'Confirmations': order['confirmations'].toString(),
  if (order['paidAt'] != null) 'Payment confirmed': dateTime(order['paidAt']),
  if (issuedVoucher(order)) 'Voucher delivery': 'Issued',
  if (order['issuedAt'] != null) 'Voucher issued': dateTime(order['issuedAt']),
  if (order['voucherExpires'] != null)
    'Voucher expires': dateTime(order['voucherExpires']),
  if (order['redemptionStatus'] != null)
    'Redemption status': order['redemptionStatus'],
  if (order['reason'] case final String reason when reason.isNotEmpty)
    'Status details': reason,
};

/// Whether the request may or may not have reached the backend.
bool connectionLost(Object error) =>
    error is ClientException ||
    error is TimeoutException ||
    error is ApiException && ['unavailable', 'internal'].contains(error.code);

String actionError(Object error) {
  if (error is ApiException) return error.message;
  if (error is ClientException || error is TimeoutException) {
    return 'Could not reach AVM bazaar. Check your internet connection and try again.';
  }
  return 'The action could not be completed. Try again.';
}
