import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'account.dart';
import 'app_lock.dart';
import 'splash.dart';
import 'balance_page.dart';
import 'deposit_sheets.dart';
import 'wallet.dart';
import 'wallet_sheets.dart';
import 'orders.dart';
import 'store.dart';
import 'demo_catalog.dart';
import 'demo_brand_logo_assets.dart';
import 'style.dart';

/// The phone's status and navigation bars. Android 15 and later draw the app behind both bars and ignore a
/// bar colour, and on phones with three buttons they add a pale backing behind the buttons unless it is turned
/// off. So both bars are transparent: the app's own dark screen shows through with light icons on top.
const systemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemStatusBarContrastEnforced: false,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.light,
  systemNavigationBarContrastEnforced: false,
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The same on older Android versions. Every screen keeps its content clear of the bars (SafeArea).
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(systemBars);
  runApp(const AvmBazaar());
}

class AvmBazaar extends StatelessWidget {
  const AvmBazaar({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AVM bazaar',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      fontFamily: 'Inter',
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.dark,
        primary: accent,
        onPrimary: onAccent,
        primaryContainer: accentSurface,
        onPrimaryContainer: accent,
        secondary: accent,
        onSecondary: onAccent,
        secondaryContainer: accentSurface,
        onSecondaryContainer: accent,
        tertiary: successInk,
        onTertiary: bg,
        surface: surface,
        surfaceDim: bg,
        surfaceBright: raisedSurface,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: bg,
        surfaceContainerLow: surface,
        surfaceContainer: surface,
        surfaceContainerHigh: raisedSurface,
        surfaceContainerHighest: raisedSurface,
        outline: muted,
        outlineVariant: line,
        error: errorInk,
        onError: bg,
        errorContainer: errorSurface,
        onErrorContainer: errorInk,
      ),
      scaffoldBackgroundColor: bg,
      appBarTheme: const AppBarTheme(
        // Without this, a page with a top bar would bring back the default navigation bar.
        systemOverlayStyle: systemBars,
        backgroundColor: bg,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dividerTheme: const DividerThemeData(color: line),
      listTileTheme: const ListTileThemeData(
        iconColor: muted,
        subtitleTextStyle: TextStyle(
          fontFamily: 'Inter',
          color: muted,
          fontSize: 13,
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: line),
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      inputDecorationTheme: const InputDecorationThemeData(
        filled: true,
        fillColor: bg,
        labelStyle: TextStyle(color: muted),
        prefixIconColor: muted,
        suffixIconColor: muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: accentSurface,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? accent : muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'Inter',
            color: selected ? accent : muted,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: raisedSurface,
        contentTextStyle: TextStyle(fontFamily: 'Inter', color: ink),
        actionTextColor: accent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          minimumSize: const Size(0, 48),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    ),
    builder: (context, child) => walletConnectTheme(child!),
    home: const Market(),
  );
}

class Market extends StatefulWidget {
  const Market({super.key});
  @override
  State<Market> createState() => _Market();
}

class _Market extends State<Market> with WidgetsBindingObserver {
  final store = Store();
  final mobileWallet = MobileWallet();
  final brandSearch = TextEditingController();
  int cataloguePages = 1;
  int page = 0, value = 1000;
  OrderGroup filter = OrderGroup.all;
  bool busy = false, ready = false, starting = false;
  bool locked = false, unlocking = false;
  DateTime? backgroundedAt;
  String? startupError;

  /// How often an open app picks up changes made in the admin portal.
  static const refreshEvery = Duration(seconds: 30);
  Timer? refreshTimer;
  static const pages = ['Marketplace', 'My vouchers', 'Activity'];
  static const icons = [
    Icons.storefront_outlined,
    Icons.confirmation_number_outlined,
    Icons.history_rounded,
  ];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    mobileWallet.link.addListener(walletChanged);
    init();
    if (live) {
      refreshTimer = Timer.periodic(refreshEvery, (_) => quietRefresh());
    }
  }

  void walletChanged() {
    if (mounted) setState(() {});
  }

  /// Whether the linked wallet pays through this phone's connection to a wallet app.
  bool get usesWalletApp =>
      live &&
      mobileWallet.supported &&
      store.connected &&
      store.walletMode == 'injected';

  WalletLink get walletLink =>
      usesWalletApp ? mobileWallet.link.value : WalletLink.ready;

  /// Why the chosen voucher cannot be bought, or empty when it can.
  String get buyReason {
    final reason = store.buyReason(value);
    // While deposits are on, the customer chooses a wallet after tapping the buy button.
    return reason.isNotEmpty || live && store.depositsOpen ? reason : payReason;
  }

  /// Vouchers are paid from the AVM bazaar balance, which a connected wallet and the QR code both fill.
  /// Only while deposits are switched off and the balance is too low is a voucher paid from the wallet.
  bool get payFromBalance =>
      live &&
      (store.depositsOpen ||
          store.deposited > 0 && store.balanceReason(value).isEmpty);

  /// Why the chosen voucher cannot be paid for, or empty when it can.
  String get payReason => payFromBalance
      ? store.balanceReason(value)
      : store.walletReason(value, walletLink);

  /// What the balance lacks for the chosen voucher.
  int get missing {
    final units = store.units(value) - store.deposited;
    return store.canBuy(value) && units > 0 ? units : 0;
  }

  /// Returns true when the customer is [buying] and enough AVM has arrived.
  Future<bool> depositScreen(
    Json deposit, {
    int sent = 0,
    bool buying = false,
  }) async {
    final buy = await showDeposit(
      context,
      deposit,
      network: '${store.walletNetwork?['name'] ?? 'AVM'}',
      load: () => store.call('depositWallet'),
      sent: sent,
      missing: missing,
      price: buying ? store.units(value) : 0,
    );
    await refresh();
    return buy && mounted;
  }

  /// Shows the customer's deposit QR code.
  Future<bool> addByQr({bool buying = false}) async {
    if (!await signIn() || !mounted) return false;
    final deposit = await store.call('depositWallet');
    return mounted && await depositScreen(deposit, buying: buying);
  }

  /// Connects a wallet if none is ready. Returns false when the customer stopped.
  Future<bool> connectedWallet() async {
    if (!store.connected || walletLink == WalletLink.none) {
      if (store.walletUnavailable && walletLink != WalletLink.none) {
        throw const WalletFlowError(
          'Your wallet balance could not be read. Pull down to try again.',
        );
      }
      await proveWallet(signIn: false);
      await refresh();
      if (!store.connected || !mounted) return false;
    }
    return true;
  }

  /// Adds AVM to the balance from the connected wallet, connecting it first if needed.
  Future<void> addFromWallet() async {
    if (!await signIn() || !mounted) return;
    if (!await connectedWallet()) return;
    final deposit = await store.call('depositWallet');
    if (!mounted) return;
    final units = await askAmount(
      context,
      walletBalance: store.balance,
      minUnits: deposit['minUnits'],
      missing: missing,
    );
    if (units == null || !mounted) return;
    await sendFromWallet(
      store.address,
      deposit['address'],
      units,
      () => store.call('depositTransaction', {'units': units}),
    );
    if (mounted) await depositScreen(deposit, sent: units);
  }

  /// Asks the connected wallet to send [units] to the customer's own deposit address, [to].
  /// [prepare] gets the transfer from the backend. [sent] records its hash, even if the customer stops
  /// waiting before the wallet answers.
  Future<void> sendFromWallet(
    String from,
    String to,
    int units,
    Future<Json> Function() prepare, {
    Future<void> Function(String txHash)? sent,
  }) async {
    final network = store.walletNetwork!;
    // The wallet must be ready before the backend is told that a payment is starting.
    if (mobileWallet.supported) {
      await connectMobile(network, expectedAddress: from);
    }
    final res = await prepare();
    if (!mounted) throw const WalletFlowError('The app was closed.');
    final transaction = object(res['transaction']);
    if (network['id'] != res['chainId'] || transaction['to'] != to) {
      throw const WalletFlowError('The payment details do not match.');
    }
    var approved = false;
    final transfer =
        (mobileWallet.supported
                ? mobileWallet.send(transaction)
                : sendWalletPayment(network, transaction))
            .then((txHash) async {
              approved = true;
              await sent?.call(txHash);
            });
    try {
      await waitForWallet(
        context,
        'Approve in SafePal',
        'Approve ${number(units / 1000000)} AVM in your wallet app, then come back here.',
        transfer,
        openWallet: mobileWallet.supported ? mobileWallet.open : null,
        cancelled: 'Stopped waiting for the wallet. If you approved it, do not send it again: it will show in your AVM bazaar balance in a few minutes.',
      );
    } on WalletFlowError {
      rethrow;
    } catch (_) {
      // Once approved, the hash is kept and sent again by the next refresh.
      if (approved) return;
      throw const WalletFlowError(
        'Your wallet did not confirm the transfer. Check its activity before trying again. If it was sent, it will show in your AVM bazaar balance in a few minutes.',
      );
    }
  }

  Future<HubChoice?> chooseWallet({bool buying = false}) => showWallets(
    context,
    balance: store.uid == null ? null : store.deposited,
    incoming: store.incoming,
    canAdd: store.depositsOpen,
    wallet: store.address,
    walletBalance: store.connected ? store.balance : null,
    walletStep: walletStep,
    price: buying ? store.units(value) : 0,
    voucher: '$brandName ₹${number(value)}',
  );

  /// Shows the table of everything that changed the AVM bazaar balance.
  Future<void> showBalance() async {
    if (!await signIn() || !mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => BalancePage(
          load: (page, type) => store.call('balanceHistory', {
            'page': page,
            'size': 20,
            if (type.isNotEmpty) 'type': type,
          }),
        ),
      ),
    );
    await refresh();
  }

  /// Shows the AVM bazaar balance and SafePal.
  Future<void> walletHub() async {
    if (!live || !store.usesDeposits) return wallet();
    switch (await chooseWallet()) {
      case HubChoice.safePal:
        await addFromWallet();
      case HubChoice.qr:
        await addByQr();
      case HubChoice.connect:
        await takeWalletStep();
      case HubChoice.disconnect:
        await disconnectWallet();
      case HubChoice.history:
        await showBalance();
      case HubChoice.balance || null:
    }
  }

  /// Asks which wallet pays, then buys the voucher. A payment from SafePal goes through the AVM bazaar
  /// balance, so every payment uses the same contract.
  Future<void> buy() async {
    if (!live || !store.depositsOpen) return checkout();
    if (!await signIn()) return;
    while (mounted) {
      // Signing in shows the customer's own limits.
      final reason = store.buyReason(value);
      if (reason.isNotEmpty) throw WalletFlowError(reason);
      switch (await chooseWallet(buying: true)) {
        case HubChoice.balance:
          return checkout();
        case HubChoice.safePal:
          if (!await connectedWallet()) return;
          return checkout(fromWallet: true);
        case HubChoice.qr:
          if (await addByQr(buying: true)) return checkout();
          return;
        case HubChoice.connect:
          await takeWalletStep();
        case HubChoice.disconnect:
          await disconnectWallet();
        case HubChoice.history:
          await showBalance();
        case null:
          return;
      }
    }
  }

  Future<void> disconnectWallet() async {
    await store.call('disconnectWallet');
    await refresh();
    await mobileWallet.disconnect();
  }

  /// What the customer can do about their wallet, or null when it is ready.
  String? get walletStep => !store.connected && store.address.isEmpty
      ? 'Connect wallet'
      : switch (walletLink) {
          WalletLink.none => 'Reconnect wallet',
          WalletLink.otherNetwork => 'Switch to AVM',
          _ => null,
        };

  Future<void> takeWalletStep() async {
    if (walletLink != WalletLink.otherNetwork) return wallet();
    await connectMobile(store.walletNetwork!, expectedAddress: store.address);
  }

  /// Updates in the background. A failure is ignored, as the next one may work.
  Future<void> quietRefresh() async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    // Opens by itself once the internet is back.
    if (!ready && startupError != null) return init();
    if (!ready || busy || locked) return;
    try {
      await refresh();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    refreshTimer?.cancel();
    mobileWallet.link.removeListener(walletChanged);
    brandSearch.dispose();
    store.close();
    unawaited(mobileWallet.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      backgroundedAt = DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    final away = backgroundedAt == null
        ? Duration.zero
        : DateTime.now().difference(backgroundedAt!);
    backgroundedAt = null;
    if (away >= AppLock.relockAfter && store.uid != null && !unlocking) {
      lockIfEnabled();
      return;
    }
    if (live && ready && !busy && !locked) action(refresh);
  }

  Future<bool> lockEnabled() async =>
      store.uid != null && await AppLock.available() && await AppLock.enabled();

  Future<void> lockIfEnabled() async {
    if (!await lockEnabled() || !mounted) return;
    setState(() => locked = true);
    await unlock();
  }

  Future<void> unlock() async {
    if (unlocking) return;
    setState(() => unlocking = true);
    final ok = await AppLock.unlock();
    if (!mounted) return;
    setState(() {
      unlocking = false;
      if (ok) locked = false;
    });
    if (ok && live && ready && !busy) action(refresh);
  }

  Future<void> signOutFromLock() async {
    try {
      await store.endSession();
    } catch (_) {
      await store.forgetSession();
    }
    await mobileWallet.disconnect();
    if (!mounted) return;
    setState(() => locked = false);
    action(refresh);
  }

  /// After a mobile sign-in, offers fingerprint or face unlock once per device.
  Future<void> offerAppLock() async {
    if (kIsWeb || !await AppLock.available() || await AppLock.enabled()) return;
    if (!mounted) return;
    final yes = await ask(
      'Unlock with fingerprint or face?',
      'Next time, open AVM bazaar with your fingerprint, face or phone PIN instead of a new WhatsApp code. You can change this in Account.',
      'Turn on',
    );
    if (yes && await AppLock.unlock()) await AppLock.setEnabled(true);
  }

  Widget lockScreen() => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Mark(),
              gap(24),
              const Icon(Icons.lock_outline_rounded, size: 40, color: muted),
              gap(12),
              t('AVM bazaar is locked', size: 20, weight: FontWeight.w600),
              gap(8),
              t(
                'Use your fingerprint, face or phone PIN to continue.',
                color: muted,
              ),
              gap(24),
              FilledButton.icon(
                icon: const Icon(Icons.fingerprint),
                label: Text(unlocking ? 'Waiting…' : 'Unlock'),
                onPressed: unlocking ? null : unlock,
              ),
              gap(8),
              TextButton(
                onPressed: unlocking ? null : signOutFromLock,
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> init() async {
    if (starting) return;
    starting = true;
    final shown = Future<void>.delayed(Splash.minimum);
    try {
      await store.init();
      selectAvailable();
      followWallet();
      final lock = await lockEnabled();
      await shown;
      ready = true;
      startupError = null;
      locked = lock;
    } catch (_) {
      await shown;
      startupError =
          'Could not load your account. Check your connection and try again.';
    } finally {
      starting = false;
    }
    if (mounted) setState(() {});
    if (locked && mounted) await unlock();
  }

  Future<void> action(Future<void> Function() fn) async {
    if (busy || !ready) return;
    setState(() => busy = true);
    try {
      await fn();
    } catch (e) {
      if (mounted) {
        final ended =
            e is ApiException &&
            e.code == 'unauthenticated' &&
            store.uid != null;
        if (ended) {
          await store.forgetSession();
          try {
            await refresh();
          } on ApiException {
            // A revoked session is cleared locally even if pricing is offline.
          }
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Text(e is WalletFlowError ? e.message : actionError(e)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> ask(
    String title,
    String detail,
    String button, {
    Widget? extra,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(detail),
                if (extra != null) ...[gap(16), extra],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(button),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> wallet() async {
    if (!live) {
      if (await ask(
            store.connected ? 'Demo wallet' : 'Connect a demo wallet',
            store.connected
                ? 'Available balance  •  ${number(store.balance / 1000000)} AVM'
                : 'Explore checkout with 1,000 simulated AVM. Demo vouchers have no monetary value.',
            store.connected ? 'Done' : 'Connect wallet',
          ) &&
          !store.connected) {
        await store.connectDemo();
      }
      return;
    }
    if (!await signIn() || !mounted) return;
    if ((store.connected || store.address.isNotEmpty) &&
        walletLink != WalletLink.none) {
      if (await showWallet(
        context,
        address: store.address,
        balance: store.connected ? number(store.balance / 1000000) : null,
        network: walletLink == WalletLink.otherNetwork
            ? 'Not on AVM'
            : '${store.walletNetwork?['name'] ?? 'AVM'}',
      )) {
        await disconnectWallet();
      }
      return;
    }
    if (mobileWallet.supported || browserWalletAvailable) {
      await proveWallet(signIn: false);
      await refresh();
      return;
    }
    if (store.network == null) {
      throw const WalletFlowError('AVM network configuration is unavailable.');
    }
    if (await ask(
      'Connect AVM wallet',
      'Verify ownership of your wallet on the AVM network.',
      'Open wallet',
    )) {
      final res = await store.call('connectWallet');
      await openLink(res['url']);
    }
  }

  /// Connects the wallet app and makes sure it is on AVM: a wallet without the network is asked to add it
  /// and a wallet on another network is asked to switch.
  Future<String> connectMobile(
    Json network, {
    String? expectedAddress,
    bool qr = false,
  }) async {
    for (var again = false; ; again = true) {
      final address = await mobileWallet.connect(
        context,
        network,
        expectedAddress: expectedAddress,
        qr: qr,
      );
      if (!mounted) throw const WalletFlowError('The app was closed.');
      if (mobileWallet.onNetwork) return address;
      final name = network['name'];
      await waitForWallet(
        context,
        mobileWallet.hasNetwork
            ? 'Switch to the $name network'
            : 'Add the $name network',
        mobileWallet.hasNetwork
            ? 'Your wallet is on another network. Approve the switch to $name in your wallet app, then come back here.'
            : 'Your wallet is not using the $name network yet. Approve adding it in your wallet app, then come back here.',
        mobileWallet.useNetwork(),
        openWallet: mobileWallet.open,
        cancelled: 'Your wallet is still on another network.',
      );
      if (!mounted) throw const WalletFlowError('The app was closed.');
      if (mobileWallet.onNetwork) return address;
      // The wallet has the network now, but shares it only with a new connection.
      await mobileWallet.disconnect();
      if (!mounted) throw const WalletFlowError('The app was closed.');
      if (again) {
        throw WalletFlowError(
          'Your wallet did not share its $name account. Choose the $name network in your wallet, then connect again.',
        );
      }
    }
  }

  Future<void> proveWallet({required bool signIn}) async {
    final network = store.walletNetwork;
    if (network == null) {
      throw const WalletFlowError('AVM network configuration is unavailable.');
    }
    WalletChoice? choice;
    if (mobileWallet.supported) {
      choice = await showConnectWallet(context, network);
      if (choice == null || !mounted) {
        throw const WalletFlowError('Wallet connection cancelled.');
      }
    }
    final String address;
    try {
      if (mobileWallet.supported) {
        await waitForWallet(
          context,
          'Getting ready…',
          'Preparing the SafePal connection.',
          mobileWallet.prepare(context, network),
        );
        if (!mounted) return;
        address = await connectMobile(network, qr: choice == WalletChoice.qr);
      } else {
        address = await connectBrowserWallet(network);
      }
    } on WalletFlowError {
      rethrow;
    } catch (_) {
      throw const WalletFlowError(
        'Could not connect the wallet to the AVM network.',
      );
    }
    // Reconnecting the wallet already linked to the account needs no new signature.
    if (!signIn &&
        store.connected &&
        store.walletMode == 'injected' &&
        address.toLowerCase() == store.address.toLowerCase()) {
      return;
    }
    final challenge = await store.call('walletChallenge', {
      'address': address,
      'signIn': signIn,
    });
    if (!mounted) return;
    final String signature;
    try {
      signature = await waitForWallet(
        context,
        'Confirm in your wallet',
        'Open your wallet app and approve the message from AVM bazaar. It is free and sends no AVM. Then come back here.',
        mobileWallet.supported
            ? mobileWallet.sign(challenge['message'], address)
            : signWalletChallenge(challenge['message'], address),
        openWallet: mobileWallet.supported ? mobileWallet.open : null,
      );
    } on WalletFlowError {
      rethrow;
    } catch (_) {
      throw const WalletFlowError(
        'Wallet signature was cancelled or unavailable.',
      );
    }
    final proof = await store.call('walletProof', {
      'id': challenge['id'],
      'signature': signature,
    });
    if (signIn) await store.useSession(proof);
  }

  /// Keeps the chosen value if the product still offers it, or picks the first that it does.
  void selectAvailable() {
    if (store.canSelect(value) || store.listed.isEmpty) return;
    value = store.listed.firstWhere(
      store.canSelect,
      orElse: () => store.listed.first,
    );
  }

  Future<void> refresh() async {
    await store.refresh();
    selectAvailable();
    followWallet();
  }

  void followWallet() {
    final network = store.walletNetwork;
    if (usesWalletApp && network != null && mounted) {
      mobileWallet.restore(context, network, store.address);
    } else {
      mobileWallet.forgetOwner();
    }
  }

  Future<bool> signIn() async {
    if (store.uid != null) return true;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AuthPage(
          store: store,
          onWalletSignIn:
              store.walletSignIn &&
                  (mobileWallet.supported || browserWalletAvailable)
              ? () => proveWallet(signIn: true)
              : null,
        ),
      ),
    );
    if (ok != true) return false;
    await refresh();
    await offerAppLock();
    return true;
  }

  Future<void> showAccount() async {
    if (!await signIn() || !mounted) return;
    final profile = await store.call('profile');
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ProfilePage(store: store, profile: profile),
      ),
    );
    if (store.uid == null) await mobileWallet.disconnect();
    await refresh();
  }

  Future<void> openLink(String text) async {
    final uri = Uri.parse(text);
    if (uri.scheme != 'https' ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('Wallet link unavailable');
    }
  }

  Future<void> checkout({bool fromWallet = false}) async {
    if (live && !store.available.contains(value)) {
      throw WalletFlowError(
        store.unavailable.isEmpty
            ? 'This denomination is unavailable.'
            : store.unavailable,
      );
    }
    void checkLimits() {
      final reason = store.limitReason(value);
      if (live && reason.isNotEmpty) throw WalletFlowError(reason);
    }

    checkLimits();
    final reason = fromWallet
        ? store.walletReason(value, WalletLink.ready)
        : payReason;
    if (reason.isNotEmpty) throw WalletFlowError(reason);
    if (!live) {
      if (!await ask(
        'Confirm demo payment',
        '₹${number(value)} ${store.demoCard.brand} gift voucher\nTotal including fees  •  ${number(store.units(value) / 1000000)} AVM',
        'Confirm payment',
      )) {
        return;
      }
      final order = await store.demoPurchase(value);
      if (mounted) await reveal(order);
      return;
    }
    final request = newId();
    final order = await store.callAgain('quote', {
      'value': value,
      'request': request,
      'product': store.product,
      if (payFromBalance) 'payWith': fromWallet ? 'wallet' : 'balance',
    });
    if (!mounted) return;
    setState(() {
      store.orders.insert(0, order);
      page = 2;
    });
    await pay(order);
  }

  /// Updates after a payment. Its own failure is not shown, as it says nothing about the payment.
  Future<void> refreshQuietly() async {
    try {
      await refresh();
    } catch (error) {
      if (error is ApiException && error.code == 'unauthenticated') rethrow;
    }
  }

  Future<void> pay(Json order) async {
    final wallet = order['fundFrom'] ?? order['sender'];
    final direct = fromBalance(order) && order['fundFrom'] == null;
    if (!await showReview(
      context,
      order,
      from: direct ? 'AVM bazaar balance' : 'SafePal wallet',
      fromDetail: direct
          ? '${number(store.deposited / 1000000)} AVM available'
          : shortAddress('$wallet'),
      left: direct ? store.deposited - (order['units'] as int) : null,
    )) {
      if (mounted && payable(order)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Text(
              'Not paid yet. You can pay in Activity until ${timeOnly(order['expires'])}.',
            ),
          ),
        );
      }
      return refreshQuietly();
    }
    if (fromBalance(order)) {
      final id = order['id'];
      if (order['fundFrom'] case final String from) {
        try {
          await sendFromWallet(
            from,
            order['sender'],
            order['units'],
            () => store.callAgain('orderTransaction', {'id': id}),
            sent: (txHash) => store.trackPayment(id, txHash),
          );
        } catch (error) {
          if (error is ApiException && error.code == 'unauthenticated') rethrow;
          if (mounted) {
            await showNotice(
              context,
              error is WalletFlowError
                  ? 'Payment not confirmed'
                  : 'Payment not completed',
              error is WalletFlowError ? error.message : actionError(error),
            );
          }
          return refreshQuietly();
        }
        await followOrder({...order, 'status': 'payment_detected'});
      } else {
        await followOrder(
          order,
          pay: () => store.call('paymentLink', {'id': id}),
        );
      }
      return;
    }
    // The wallet must be ready before the order is marked as being paid.
    final linked = store.network, payer = order['sender'];
    if (mobileWallet.supported &&
        store.walletMode == 'injected' &&
        linked != null &&
        payer is String) {
      await connectMobile(linked, expectedAddress: payer);
    }
    final res = await store.call('paymentLink', {'id': order['id']});
    if (res['url'] != null) {
      await openLink(res['url']);
    } else {
      final network = store.network;
      if (network == null ||
          !(mobileWallet.supported || browserWalletAvailable) ||
          network['id'] != res['chainId']) {
        throw const WalletFlowError(
          'Connect the AVM wallet used for this order.',
        );
      }
      final transaction = object(res['transaction']);
      if (mobileWallet.supported) {
        final sender = transaction['from'];
        if (sender is! String || !mounted) {
          throw const WalletFlowError('The order has no wallet address.');
        }
        await connectMobile(network, expectedAddress: sender);
      }
      if (!mounted) return;
      var sent = false;
      // The hash is recorded even if the customer stops waiting before the wallet answers.
      final payment =
          (mobileWallet.supported
                  ? mobileWallet.send(transaction)
                  : sendWalletPayment(network, transaction))
              .then((txHash) {
                sent = true;
                return store.trackPayment(order['id'], txHash);
              });
      try {
        await waitForWallet(
          context,
          'Confirm the payment',
          'Approve ${number(order['units'] / 1000000)} AVM in your wallet app, then come back here.',
          payment,
          openWallet: mobileWallet.supported ? mobileWallet.open : null,
          cancelled: 'Stopped waiting for the wallet. If you approved the payment, do not pay again: it will show in your orders.',
        );
      } on WalletFlowError {
        rethrow;
      } catch (_) {
        if (sent) rethrow;
        throw const WalletFlowError(
          'The wallet did not return a transaction hash. Check wallet activity before trying again.',
        );
      }
      await refresh();
    }
    if (mounted) setState(() => page = 2);
  }

  /// Shows the payment until the voucher is ready, then its code. [pay] makes the payment meanwhile.
  Future<void> followOrder(Json order, {Future<void> Function()? pay}) async {
    if (!mounted) return;
    setState(() => page = 2);
    final ready = await showProgress(
      context,
      order,
      pay: pay,
      load: () async {
        // A payment the backend could not be told about is sent again.
        await store.retryPendingPayments();
        return store.call('order', {'id': order['id']});
      },
      confirmations: confirmations,
    );
    final update = refreshQuietly();
    try {
      if (ready != null && mounted) await reveal(ready);
    } finally {
      await update;
    }
  }

  Future<void> orderDetail(Json order) async {
    final selected = await showOrder(
      context,
      order,
      logo: orderLogo(order),
      confirmations: confirmations,
    );
    if (!mounted) return;
    switch (selected) {
      case 'code':
        await reveal(order);
      case 'pay':
        await pay(order);
      case 'received':
        await store.call('acknowledgeVoucher', {'id': order['id']});
        await refresh();
      case 'hash':
        final hash = await showDialog<String>(
          context: context,
          builder: (_) => const _TransactionHashDialog(),
        );
        if (hash == null) return;
        await store.trackPayment(order['id'], hash);
        await refresh();
    }
  }

  Future<void> reveal(Json order) async {
    final credentials = live
        ? await store.call('reveal', {'id': order['id']})
        : {'code': order['code']};
    if (!mounted) return;
    final code = credentials['code'] as String? ?? '';
    final pin = credentials['pin'] as String? ?? '';
    final activationCode = credentials['activationCode'] as String? ?? '';
    final activationUrl = credentials['activationUrl'] as String? ?? '';
    final barcode = credentials['barcode'] as String? ?? '';
    final labels = (order['credentialLabels'] as Map?) ?? const {};
    String label(String key, String fallback) {
      final value = labels[key];
      return value is String && value.isNotEmpty ? value : fallback;
    }

    final special = (order['specialInstruction'] as Map?) ?? const {};
    final specialLabel = special['label'] as String? ?? '';
    final specialUrl = special['url'] as String? ?? '';
    final balanceInstruction = order['balanceInstruction'] as String? ?? '';
    final redemptionUrl = order['redemptionUrl'] as String? ?? '';
    final brand = voucherBrand(order);
    final instructions = order['redemptionInstructions'] as String? ?? '';
    final validity = order['voucherValidity'] as String? ?? '';
    final amazonIndia =
        live &&
        brand.toLowerCase().contains('amazon') &&
        (order['country'] == null || order['country'] == 'IN');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Your $brand voucher'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              t(
                '₹${number(order['value'])}',
                size: 30,
                weight: FontWeight.bold,
              ),
              gap(12),
              if (code.isNotEmpty)
                CodeBox(label: label('code', 'Voucher code'), value: code),
              if (pin.isNotEmpty)
                CodeBox(label: label('pin', 'PIN'), value: pin),
              if (activationCode.isNotEmpty)
                CodeBox(
                  label: label('activationCode', 'Activation code'),
                  value: activationCode,
                ),
              if (barcode.isNotEmpty) CodeBox(label: 'Barcode', value: barcode),
              if (live) ...[
                if (order['issuedAt'] != null)
                  t(
                    'Issued ${dateTime(order['issuedAt'])}',
                    size: 13,
                    color: muted,
                  ),
                if (order['voucherExpires'] != null)
                  t(
                    'Use by ${dateTime(order['voucherExpires'])}',
                    size: 13,
                    color: muted,
                  )
                else if (validity.isNotEmpty)
                  Text(validity),
              ],
              gap(12),
              Text(
                instructions.isNotEmpty
                    ? instructions
                    : live
                    ? 'Use this gift card through the issuer’s supported redemption channels.'
                    : 'This demo code has no redemption value.',
              ),
              if (specialLabel.isNotEmpty) ...[gap(8), Text(specialLabel)],
              if (balanceInstruction.isNotEmpty) ...[
                gap(8),
                Text('Balance check: $balanceInstruction'),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if (activationUrl.isNotEmpty)
            FilledButton(
              onPressed: () => openLink(activationUrl),
              child: const Text('Activate'),
            ),
          if (redemptionUrl.isNotEmpty)
            TextButton(
              onPressed: () => openLink(redemptionUrl),
              child: const Text('Redeem online'),
            ),
          if (specialUrl.isNotEmpty)
            TextButton(
              onPressed: () => openLink(specialUrl),
              child: Text(specialLabel.isNotEmpty ? specialLabel : 'More info'),
            ),
          if (amazonIndia)
            FilledButton(
              onPressed: () => openLink('https://www.amazon.in/gc/redeem'),
              child: const Text('Open Amazon'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    if (viewport.isEmpty) return const SizedBox.shrink();
    if (!ready && startupError == null) return const Splash();
    if (locked) return lockScreen();
    final w = viewport.width;
    final wide = w >= 850;
    final inset = w >= 1200
        ? 40.0
        : w >= 650
        ? 28.0
        : 18.0;
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(wide ? 74 : 62),
        child: Container(
          decoration: const BoxDecoration(
            color: bg,
            border: Border(bottom: BorderSide(color: line)),
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Mark(),
                            hgap(9),
                            const Flexible(flex: 5, child: BrandName()),
                            if (wide) ...[
                              hgap(24),
                              for (int i = 0; i < 3; i++)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: page == i
                                          ? accent
                                          : muted,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      textStyle: TextStyle(
                                        fontFamily: 'Inter',
                                        fontWeight: page == i
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 15,
                                        vertical: 13,
                                      ),
                                    ),
                                    onPressed: () => setState(() => page = i),
                                    icon: Icon(icons[i], size: 17),
                                    label: Text(pages[i]),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                      hgap(10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          side: BorderSide(
                            color: store.connected ? line : accent,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: ready && !busy
                            ? () => action(walletHub)
                            : null,
                        icon: const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 18,
                        ),
                        label: Text(
                          payFromBalance
                              ? store.uid != null && store.deposited > 0
                                    ? '${number((store.deposited ~/ 10000) / 100)} AVM'
                                    : 'Wallet'
                              : usesWalletApp && walletLink == WalletLink.none
                              ? 'Reconnect'
                              : store.connected
                              // Rounded down, as the full amount does not fit on a phone.
                              ? '${number((store.balance ~/ 10000) / 100)} AVM'
                              : live && store.address.isNotEmpty
                              ? 'Wallet'
                              : live && w < 600
                              ? 'Connect'
                              : 'Connect wallet',
                        ),
                      ),
                      if (live && store.uid == null)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.only(left: 12),
                          ),
                          onPressed: ready && !busy
                              ? () => action(showAccount)
                              : null,
                          child: const Text('Sign in'),
                        )
                      else if (live)
                        IconButton(
                          // Lines the icon up with the page edge.
                          padding: const EdgeInsets.only(left: 12),
                          alignment: Alignment.centerRight,
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 48,
                          ),
                          onPressed: ready && !busy
                              ? () => action(showAccount)
                              : null,
                          icon: const Icon(Icons.person_outline),
                          tooltip: 'Account',
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Always shown, so it never vanishes when a voucher sells out.
                if (live && ready && page == 0 && store.products.isNotEmpty)
                  buyBar(buyReason),
                DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: line)),
                  ),
                  child: NavigationBar(
                    height: 64,
                    selectedIndex: page,
                    onDestinationSelected: (i) => setState(() => page = i),
                    destinations: [
                      for (int i = 0; i < 3; i++)
                        NavigationDestination(
                          icon: Icon(icons[i]),
                          label: pages[i],
                        ),
                    ],
                  ),
                ),
              ],
            ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async {
            if (live) await action(refresh);
          },
          child: SingleChildScrollView(
            key: ValueKey(page),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(inset, wide ? 36 : 24, inset, 38),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icons[page], size: 15, color: accent),
                        hgap(7),
                        t(
                          page == 0 ? 'VOUCHER MARKETPLACE' : 'YOUR ACCOUNT',
                          color: accent,
                          size: 11,
                          weight: FontWeight.w800,
                          spacing: 1.5,
                        ),
                        const Spacer(),
                        if (!live) t('●  Demo mode', size: 12, color: muted),
                      ],
                    ),
                    gap(9),
                    Row(
                      children: [
                        Expanded(
                          child: t(
                            page == 0 ? 'Buy a voucher' : pages[page],
                            size: wide ? 39 : 31,
                            height: 1.12,
                            spacing: -1.4,
                            weight: FontWeight.w800,
                          ),
                        ),
                        if (live && page != 0 && store.uid != null)
                          IconButton(
                            tooltip: 'Refresh',
                            padding: const EdgeInsets.only(left: 16),
                            alignment: Alignment.centerRight,
                            constraints: const BoxConstraints(
                              minWidth: 40,
                              minHeight: 40,
                            ),
                            onPressed: busy ? null : () => action(refresh),
                            icon: const Icon(Icons.refresh, color: accent),
                          ),
                      ],
                    ),
                    gap(9),
                    t(
                      [
                        live ? 'Use AVM Coins to buy available gift cards.' : 'Try buying digital gift cards with simulated AVM.',
                        'Your gift voucher codes, ready to use.',
                        'Follow your orders and payments.',
                      ][page],
                      color: muted,
                      size: 15,
                    ),
                    gap(wide ? 26 : 20),
                    if (startupError != null)
                      box(
                        Row(
                          children: [
                            Expanded(child: Text(startupError!)),
                            TextButton(
                              onPressed: () {
                                if (starting) return;
                                setState(() => startupError = null);
                                init();
                              },
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    if (page == 0) ...[
                      if (ready &&
                          store.connected &&
                          !payFromBalance &&
                          walletStep != null) ...[
                        walletNotice(walletStep!),
                        gap(16),
                      ],
                      if (!live || store.products.isNotEmpty) ...[
                        catalogue(),
                        gap(20),
                      ],
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 17,
                              child: Column(
                                children: [hero(), gap(20), denominations()],
                              ),
                            ),
                            hgap(22),
                            Expanded(
                              flex: 10,
                              child: Column(
                                children: [summary(), gap(18), guide()],
                              ),
                            ),
                          ],
                        )
                      else ...[
                        // On a phone the chosen tile already shows the product.
                        if (!live) ...[hero(), gap(16)],
                        denominations(),
                        gap(16),
                        summary(),
                        gap(16),
                        guide(),
                      ],
                    ] else
                      history(),
                    gap(28),
                    const Center(child: LegalLinks()),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool get amazonCard => live
      ? store.product == 'amazon-in' ||
            store.region.toLowerCase().contains('amazon')
      : store.demoCard == amazonDemo;
  String get brandName =>
      live ? (amazonCard ? 'Amazon' : store.region) : store.demoCard.brand;

  // Each entry has a name to show and search, an image and what tapping it does.
  List<
    ({
      String name,
      IconData icon,
      String image,
      bool soldOut,
      int? left,
      bool selected,
      VoidCallback choose,
    })
  >
  get catalogueEntries => live
      ? [
          for (final product in store.products)
            (
              name: product['region'] as String,
              icon: Icons.card_giftcard_outlined,
              image: productImage(product),
              soldOut: soldOut(product),
              left: stockTotal(product),
              selected: product['id'] == store.product,
              choose: () => store.chooseProduct(product['id']),
            ),
        ]
      : [
          for (final card in demoGiftCards)
            (
              name: card.brand,
              icon: card.icon,
              image: '',
              soldOut: false,
              left: null,
              selected: store.demoCard == card,
              choose: () => store.chooseDemoCard(card),
            ),
        ];

  Widget catalogue() => LayoutBuilder(
    builder: (context, constraints) {
      final maxWidth = constraints.maxWidth;
      final mobile = maxWidth < 600;
      final columns = mobile ? 2 : (maxWidth / 170).floor().clamp(3, 7);
      final width = ((maxWidth - (columns - 1) * 8) / columns)
          .clamp(0.0, maxWidth)
          .toDouble();
      final words = brandSearch.text
          .split(RegExp(r'\s+'))
          .map(giftCardKey)
          .where((word) => word.isNotEmpty)
          .toList();
      final matches = catalogueEntries.where((card) {
        final key = giftCardKey(card.name);
        return words.every(key.contains);
      }).toList();
      final limit = columns * 2 * cataloguePages;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          t('Gift cards', size: 17, weight: FontWeight.w700),
          gap(10),
          TextField(
            controller: brandSearch,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() => cataloguePages = 1),
            decoration: InputDecoration(
              labelText: 'Search brands or vouchers',
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
              suffixIcon: brandSearch.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(() {
                        brandSearch.clear();
                        cataloguePages = 1;
                      }),
                      icon: const Icon(Icons.clear),
                    ),
            ),
          ),
          gap(10),
          if (matches.isEmpty)
            const Text('No matching gift cards.')
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final card in matches.take(limit))
                  SizedBox(width: width, child: catalogueTile(card)),
              ],
            ),
          if (matches.length > limit) ...[
            gap(8),
            OutlinedButton(
              onPressed: () => setState(() => cataloguePages++),
              child: Text('Show more gift cards (${matches.length - limit})'),
            ),
          ],
        ],
      );
    },
  );

  Widget catalogueTile(
    ({
      String name,
      IconData icon,
      String image,
      bool soldOut,
      int? left,
      bool selected,
      VoidCallback choose,
    })
    card,
  ) {
    final selected = card.selected;
    return Semantics(
      selected: selected,
      button: true,
      child: Tooltip(
        message: card.name,
        child: Material(
          color: selected ? accentSurface : surface,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: selected ? accent : line),
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: busy
                ? null
                : () {
                    FocusScope.of(context).unfocus();
                    setState(() {
                      card.choose();
                      selectAvailable();
                    });
                  },
            child: SizedBox(
              height: 90,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    brandMark(
                      card.name,
                      card.icon,
                      width: 92,
                      height: card.image.isEmpty ? 30 : 44,
                      image: card.image,
                    ),
                    gap(5),
                    Flexible(
                      child: Text(
                        card.name,
                        maxLines: card.soldOut
                            ? 1
                            : card.image.isEmpty
                            ? 3
                            : 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: selected ? accent : ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (card.soldOut)
                      t('Out of stock', size: 10, color: muted)
                    else if (card.left != null)
                      t(
                        '${number(card.left!)} available',
                        size: 10,
                        color: muted,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget brandMark(
    String brand,
    IconData fallback, {
    required double width,
    required double height,
    String image = '',
  }) {
    final asset = demoBrandLogoAssets[giftCardKey(brand)];
    final icon = Icon(fallback, color: accent, size: height * .65);
    if (image.isNotEmpty) {
      return SizedBox(
        width: width,
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Image.network(
            image,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
            // Offline or removed images fall back to the built-in logo or icon.
            errorBuilder: (_, _, _) =>
                brandMark(brand, fallback, width: width, height: height),
          ),
        ),
      );
    }
    if (asset == null) return SizedBox(height: height, child: icon);
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Image.asset(
          'assets/brand-logos/$asset',
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => icon,
        ),
      ),
    );
  }

  Widget hero() => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final small = width < 455;
      final showArtwork = live && amazonCard && store.image.isEmpty;
      final height = small ? 196.0 : 243.0;
      return ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Container(
          height: height,
          color: surface,
          foregroundDecoration: BoxDecoration(
            border: Border.all(color: line),
            borderRadius: BorderRadius.circular(17),
          ),
          child: Stack(
            children: [
              if (!showArtwork)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: width * .42,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: RadialGradient(
                        colors: [accentSurface, surface],
                      ),
                    ),
                    child: Center(
                      child: brandMark(
                        brandName,
                        live
                            ? Icons.card_giftcard_outlined
                            : store.demoCard.icon,
                        width: width * .34,
                        height: small ? 76 : 118,
                        image: store.image,
                      ),
                    ),
                  ),
                ),
              if (showArtwork)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: width * .64,
                  child: ColorFiltered(
                    // Map luminance to warm tones so the existing art fits the palette.
                    colorFilter: const ColorFilter.matrix([
                      0.24,
                      0.82,
                      0.08,
                      0,
                      8,
                      0.20,
                      0.67,
                      0.07,
                      0,
                      8,
                      0.13,
                      0.43,
                      0.04,
                      0,
                      8,
                      0,
                      0,
                      0,
                      1,
                      0,
                    ]),
                    child: Image.asset(
                      'assets/amazon-voucher.webp',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              if (showArtwork)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [surface, surface, surface.withAlpha(0)],
                        stops: [0, small ? 0.31 : 0.30, .62],
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  small ? 18 : 28,
                  small ? 18 : 28,
                  showArtwork ? (small ? 18 : 28) : width * .42,
                  small ? 18 : 28,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: accentSurface,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.bolt_rounded,
                            size: 13,
                            color: accent,
                          ),
                          hgap(4),
                          t(
                            'DIGITAL VOUCHER',
                            size: 9,
                            spacing: 1,
                            color: accent,
                            weight: FontWeight.w700,
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      amazonCard && store.country == 'IN'
                          ? 'Amazon.in'
                          : brandName,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: brandName.length > 28
                            ? (small ? 17 : 24)
                            : (small ? 25 : 37),
                        color: ink,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.8,
                        height: 1.08,
                      ),
                    ),
                    t(
                      'Gift Voucher',
                      size: small ? 25 : 34,
                      color: accent,
                      weight: FontWeight.w600,
                      spacing: -1,
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        const Icon(Icons.language, size: 15, color: muted),
                        hgap(6),
                        Flexible(
                          child: t(
                            live || amazonCard ? store.region : 'India',
                            color: muted,
                            size: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  /// Keeps the price and the buy button in reach on a phone.
  /// [reason] says why the chosen voucher cannot be bought, if it cannot.
  Widget buyBar(String reason) => Container(
    decoration: const BoxDecoration(
      color: surface,
      border: Border(top: BorderSide(color: line)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$brandName ₹${number(value)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              if (reason.isEmpty)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: t(
                    'Pay ${number(store.units(value) / 1000000)} AVM',
                    size: 16,
                    weight: FontWeight.w700,
                  ),
                )
              else
                Text(
                  reason,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        hgap(12),
        FilledButton(
          onPressed: busy || reason.isNotEmpty ? null : () => action(buy),
          child: Text(busy ? 'Please wait…' : 'Buy now'),
        ),
      ],
    ),
  );

  /// Tells the customer their wallet needs attention, with a button that fixes it.
  Widget walletNotice(String step) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: accentSurface,
      border: Border.all(color: accent),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: accent),
            hgap(10),
            Expanded(
              child: t(
                store.walletReason(value, walletLink),
                weight: FontWeight.w600,
              ),
            ),
          ],
        ),
        gap(12),
        FilledButton(
          onPressed: busy ? null : () => action(takeWalletStep),
          child: Text(step),
        ),
      ],
    ),
  );

  Widget denominations() => box(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            tileIcon(Icons.confirmation_number_outlined),
            hgap(11),
            Expanded(
              child: t(
                'Select denomination',
                size: 20,
                weight: FontWeight.w700,
                spacing: -.5,
              ),
            ),
          ],
        ),
        gap(9),
        t('Choose the value of your gift voucher.', color: muted),
        gap(18),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final columns = width > 470 ? 4 : 2;
            final tileWidth = ((width - (columns - 1) * 10) / columns)
                .clamp(0.0, width)
                .toDouble();
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final v in store.listed)
                  SizedBox(
                    width: tileWidth,
                    child: Semantics(
                      selected: v == value && store.canSelect(v),
                      enabled: store.canSelect(v),
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: busy || !store.canSelect(v)
                            ? null
                            : () => setState(() => value = v),
                        child: Container(
                          height: 60,
                          decoration: BoxDecoration(
                            color: v == value && store.canSelect(v)
                                ? accentSurface
                                : raisedSurface,
                            border: Border.all(
                              color: v == value && store.canSelect(v)
                                  ? accent
                                  : line,
                              width: v == value ? 1.6 : 1,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Stack(
                            children: [
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    t(
                                      '₹${number(v)}',
                                      size: 19,
                                      color: !store.canSelect(v)
                                          ? muted
                                          : v == value
                                          ? accent
                                          : ink,
                                      weight: FontWeight.w700,
                                    ),
                                    if (store.outOfStock.contains(v))
                                      t('Out of stock', size: 10, color: muted)
                                    else if (live && store.left[v] != null)
                                      t(
                                        '${number(store.left[v]!)} left',
                                        size: 10,
                                        color: muted,
                                      ),
                                  ],
                                ),
                              ),
                              if (v == value && store.canSelect(v))
                                const Positioned(
                                  top: 3,
                                  right: 3,
                                  child: Icon(
                                    Icons.check_circle,
                                    size: 13,
                                    color: accent,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (store.unavailable.isNotEmpty) ...[gap(12), Text(store.unavailable)],
        if (live && store.limits.isNotEmpty) ...[
          gap(14),
          for (final limit in store.limits.entries)
            AmountRow(limit.key, limit.value, size: 13),
        ],
        // Say why a listed value is greyed out, once per reason.
        if (live && store.unavailable.isEmpty)
          for (final reason in {
            for (final v in store.listed)
              if (store.limitReason(v).isNotEmpty)
                store.limitReason(v)
              else if (!store.available.contains(v) &&
                  !store.outOfStock.contains(v))
                'Some values are unavailable right now.',
          }) ...[
            gap(6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, size: 15, color: muted),
                hgap(7),
                Expanded(child: t(reason, color: muted, size: 12)),
              ],
            ),
          ],
        if (store.terms.isNotEmpty ||
            store.voucherValidity.isNotEmpty ||
            store.redemptionInstructions.isNotEmpty)
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Voucher terms'),
                content: SingleChildScrollView(
                  child: Entries({
                    'Terms and conditions': store.terms,
                    'Validity': store.voucherValidity,
                    'Redemption instructions': store.redemptionInstructions,
                  }),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
            child: const Text('Voucher terms and conditions'),
          ),
        gap(19),
        Row(
          children: [
            const Icon(Icons.currency_exchange_rounded, color: muted, size: 15),
            hgap(8),
            Expanded(
              child: t(
                'Exchange rate   1 AVM = ₹${number(store.rate / 100)}',
                color: muted,
                size: 13,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget detail(String label, String val) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(child: t(label, color: muted)),
        t(val, weight: FontWeight.w600),
      ],
    ),
  );
  Widget summary() => box(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            tileIcon(Icons.receipt_long_outlined),
            hgap(11),
            Expanded(
              child: t(
                'Order summary',
                size: 20,
                weight: FontWeight.w700,
                spacing: -.5,
              ),
            ),
          ],
        ),
        gap(19),
        Row(
          children: [
            if (!live || store.image.isNotEmpty)
              brandMark(
                brandName,
                live ? Icons.card_giftcard_outlined : store.demoCard.icon,
                width: 56,
                height: 36,
                image: store.image,
              )
            else if (amazonCard)
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accentSurface,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Center(
                  child: t(
                    'a',
                    size: 31,
                    color: accent,
                    weight: FontWeight.w800,
                    height: 1,
                  ),
                ),
              )
            else
              tileIcon(Icons.card_giftcard_outlined, size: 42),
            hgap(11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  t('$brandName Gift Voucher', weight: FontWeight.w700),
                  t('Digital delivery', color: muted, size: 12),
                ],
              ),
            ),
          ],
        ),
        gap(13),
        const Divider(color: line),
        detail('Voucher value', '₹${number(value)}'),
        detail(
          'Service fee (${number(store.feeBps / 100)}%)',
          '₹${number(store.fee(value) / 100)}',
        ),
        gap(7),
        const Divider(color: line),
        gap(8),
        Row(
          children: [
            t('Total payable', weight: FontWeight.w700),
            hgap(12),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: t(
                  '${number(store.units(value) / 1000000)} AVM',
                  size: 23,
                  color: accent,
                  spacing: -.6,
                  weight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: t(
            '≈ ₹${number(value + store.fee(value) / 100)}',
            color: muted,
            size: 12,
          ),
        ),
        if (live && ready && store.uid != null && payFromBalance) ...[
          gap(8),
          detail(
            'AVM bazaar balance',
            '${number(store.deposited / 1000000)} AVM',
          ),
          if (store.incoming > 0)
            detail('On its way', '${number(store.incoming / 1000000)} AVM'),
        ],
        if (live && ready && store.connected && store.depositsOpen)
          detail('SafePal wallet', '${number(store.balance / 1000000)} AVM'),
        if (ready && !payFromBalance && payReason.isNotEmpty) ...[
          gap(10),
          t(
            payReason,
            color: store.connected && walletLink == WalletLink.ready
                ? errorInk
                : muted,
            size: 13,
          ),
          if (walletStep case final step?) ...[
            gap(10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: accent,
                ),
                onPressed: busy ? null : () => action(takeWalletStep),
                icon: const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 18,
                ),
                label: Text(step),
              ),
            ),
          ],
        ],
        gap(18),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: busy || !ready || buyReason.isNotEmpty
                ? null
                : () => action(buy),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    busy ? 'Please wait…' : 'Review purchase',
                    textAlign: TextAlign.center,
                  ),
                ),
                hgap(9),
                const Icon(Icons.arrow_forward_rounded, size: 18),
              ],
            ),
          ),
        ),
        gap(12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, color: muted, size: 13),
            hgap(5),
            t(
              !live
                  ? 'Sandbox checkout'
                  : payFromBalance
                  ? 'You choose your wallet next'
                  : 'Wallet-authorized payment',
              color: muted,
              size: 12,
            ),
          ],
        ),
      ],
    ),
  );

  /// Confirmations a payment needs, or null when the backend does not say.
  int? get confirmations => store.network?['minConfirmations'] as int?;

  Widget guide() => ProcessNote(
    confirmations: confirmations,
    deposits: live && store.depositsOpen,
  );

  Widget orderLogo(Json order) {
    final image = store.imageFor(order);
    return live &&
            image.isEmpty &&
            demoBrandLogoAssets[giftCardKey(voucherBrand(order))] == null
        ? tileIcon(Icons.redeem, size: 48)
        : brandMark(
            voucherBrand(order),
            Icons.redeem,
            width: 48,
            height: 36,
            image: image,
          );
  }

  Widget history() {
    final vouchers = page == 1;
    if (live && store.uid == null) {
      return emptyPage(
        vouchers
            ? 'Sign in to see your vouchers'
            : 'Sign in to see your orders',
        'Your vouchers and payments are kept in your account.',
        'Sign in',
        ready && !busy ? () => action(showAccount) : null,
      );
    }
    final open = store.orders
        .where((o) => orderGroup(o) == OrderGroup.open)
        .length;
    final list = store.orders
        .where(
          (o) => vouchers
              ? issuedVoucher(o)
              : filter == OrderGroup.all || orderGroup(o) == filter,
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (vouchers && open > 0) ...[
          Material(
            color: accentSurface,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() {
                filter = OrderGroup.open;
                page = 2;
              }),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.timelapse, color: accent, size: 20),
                    hgap(10),
                    Expanded(
                      child: t(
                        open == 1
                            ? '1 order is in progress'
                            : '$open orders are in progress',
                        weight: FontWeight.w600,
                      ),
                    ),
                    hgap(8),
                    t('View', color: accent, weight: FontWeight.w700),
                  ],
                ),
              ),
            ),
          ),
          gap(14),
        ],
        if (!vouchers && live && store.usesDeposits) ...[
          Material(
            color: accentSurface,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: busy ? null : () => action(showBalance),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(Icons.savings_outlined, color: accent, size: 22),
                    hgap(12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          t('AVM bazaar balance', size: 12, color: muted),
                          t(
                            '${number(store.deposited / 1000000)} AVM',
                            size: 16,
                            weight: FontWeight.w700,
                          ),
                        ],
                      ),
                    ),
                    hgap(8),
                    t('History', color: accent, weight: FontWeight.w700),
                  ],
                ),
              ),
            ),
          ),
          gap(14),
        ],
        if (!vouchers && store.orders.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                for (final group in OrderGroup.values)
                  ChoiceChip(
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    label: Text(group.label),
                    labelStyle: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: filter == group ? accent : ink,
                    ),
                    showCheckmark: false,
                    selected: filter == group,
                    selectedColor: accentSurface,
                    backgroundColor: surface,
                    side: BorderSide(color: filter == group ? accent : line),
                    onSelected: (_) => setState(() => filter = group),
                  ),
              ],
            ),
          ),
          gap(14),
        ],
        if (list.isEmpty)
          emptyPage(
            vouchers
                ? 'No vouchers yet'
                : store.orders.isEmpty
                ? 'No activity yet'
                : 'Nothing here',
            vouchers
                ? 'Vouchers you buy appear here with their codes.'
                : store.orders.isEmpty
                ? 'Your orders and payments appear here.'
                : 'None of your recent orders match this filter.',
            'Browse gift cards',
            () => setState(() => page = 0),
          )
        else
          for (final o in list)
            if (vouchers)
              VoucherCard(
                order: o,
                logo: orderLogo(o),
                onCode: busy ? null : () => action(() => reveal(o)),
                onDetails: busy ? null : () => action(() => orderDetail(o)),
              )
            else
              ActivityCard(
                order: o,
                logo: orderLogo(o),
                confirmations: confirmations,
                onTap: busy ? null : () => action(() => orderDetail(o)),
                onPay: live && !busy ? () => action(() => pay(o)) : null,
              ),
        if (store.more)
          Center(
            child: TextButton(
              onPressed: busy
                  ? null
                  : () => action(
                      () => store.loadMore(
                        (o) => vouchers
                            ? issuedVoucher(o)
                            : filter == OrderGroup.all ||
                                  orderGroup(o) == filter,
                      ),
                    ),
              child: const Text('Load older orders'),
            ),
          ),
      ],
    );
  }

  Widget emptyPage(
    String title,
    String detail,
    String button,
    VoidCallback? onPressed,
  ) => box(
    Column(
      children: [
        gap(16),
        tileIcon(icons[page], size: 52),
        gap(16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
        gap(6),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, height: 1.4),
        ),
        gap(20),
        FilledButton(onPressed: onPressed, child: Text(button)),
        gap(16),
      ],
    ),
  );
}

class _TransactionHashDialog extends StatefulWidget {
  const _TransactionHashDialog();

  @override
  State<_TransactionHashDialog> createState() => _TransactionHashDialogState();
}

class _TransactionHashDialogState extends State<_TransactionHashDialog> {
  final field = TextEditingController();
  final form = GlobalKey<FormState>();

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Submit transaction hash'),
    content: Form(
      key: form,
      child: TextFormField(
        controller: field,
        decoration: const InputDecoration(labelText: 'AVM transaction hash'),
        validator: (text) =>
            RegExp(r'^0x[0-9a-fA-F]{64}$').hasMatch(text?.trim() ?? '')
            ? null
            : 'Enter a valid transaction hash.',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, field.text.trim());
          }
        },
        child: const Text('Track payment'),
      ),
    ],
  );
}
