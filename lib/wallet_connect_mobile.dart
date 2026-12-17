import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:reown_appkit/reown_appkit.dart';
import 'package:url_launcher/url_launcher.dart' as links;

import 'style.dart';
import 'wallet.dart' show WalletFlowError, WalletLink, chainNumber;

const _projectId = String.fromEnvironment(
  'REOWN_PROJECT_ID',
  defaultValue: 'b4e624d0429ccccb09c8b1d79f095213',
);

/// SafePal in the WalletConnect directory. It is the only wallet customers can connect.
const _safePalId =
    '0b415a746fb9ee99cce155c2ceca0c6f6061b1dbca2d722b3ba16381d0562150';
const _switchChain = 'wallet_switchEthereumChain';
const _addChain = 'wallet_addEthereumChain';

/// Asked for beside AVM, so a wallet that does not have AVM yet can still connect and then add it.
const _ethereum = ReownAppKitModalNetworkInfo(
  name: 'Ethereum',
  chainId: 'eip155:1',
  currency: 'ETH',
  rpcUrl: 'https://ethereum-rpc.publicnode.com',
  explorerUrl: 'https://etherscan.io',
);
final _addressFormat = RegExp(r'^0x[0-9a-fA-F]{40}$');

Widget walletConnectTheme(Widget child) => ReownAppKitModalTheme(
  isDarkMode: true,
  themeData: ReownAppKitModalThemeData(
    darkColors: ReownAppKitModalColors.darkMode.copyWith(
      accent100: accent,
      accent090: const Color(0xfff0b90b),
      accent080: accent,
      foreground100: ink,
      foreground150: muted,
      background100: bg,
      background125: surface,
      background150: raisedSurface,
      inverse100: onAccent,
      success100: successInk,
      error100: errorInk,
    ),
  ),
  child: child,
);

class MobileWallet {
  ReownAppKitModal? _modal;
  ReownAppKitModalNetworkInfo? _network;

  bool get supported => Platform.isAndroid || Platform.isIOS;

  Future<ReownAppKitModal>? _starting;

  /// Follows the connection, including changes the customer makes in the wallet app.
  final link = ValueNotifier(WalletLink.none);

  /// The wallet linked to the account. Another wallet on this phone does not count as connected.
  String? _owner;

  /// The network the wallet last said it is on, or null when it has not said.
  int? _walletChain;

  void _updateLink() {
    link.value = _approvedAddress(expectedAddress: _owner) == null
        ? _starting == null
              ? WalletLink.none
              : WalletLink.checking
        : onNetwork
        ? WalletLink.ready
        : WalletLink.otherNetwork;
  }

  /// Whether the wallet shares an AVM account with this app.
  bool get hasNetwork => _approvedAddress(avmOnly: true) != null;

  /// Whether payments would go out on AVM. A wallet that cannot be asked to switch follows the network
  /// named in each request.
  bool get onNetwork =>
      hasNetwork &&
      (_walletChain == null ||
          _walletChain == chainNumber(_network?.chainId) ||
          !_can(_switchChain) && !_can(_addChain));

  bool _can(String method) =>
      _modal?.session
          ?.getApprovedMethods(namespace: 'eip155')
          ?.contains(method) ??
      false;

  /// Brings back the connection kept from last time, for the wallet linked to the account.
  void restore(
    BuildContext context,
    Map<String, dynamic> network,
    String owner,
  ) {
    _owner = owner;
    if (_modal == null && _starting == null) {
      unawaited(
        _initialize(context, network).then<void>((_) {}, onError: (_) {}),
      );
    }
    _updateLink();
  }

  void forgetOwner() {
    _owner = null;
    _updateLink();
  }

  /// Trying again while it is still starting joins the first attempt.
  Future<ReownAppKitModal> _initialize(
    BuildContext context,
    Map<String, dynamic> network,
  ) => _starting ??= _start(context, network).whenComplete(() {
    _starting = null;
    _updateLink();
  });

  Future<ReownAppKitModal> _start(
    BuildContext context,
    Map<String, dynamic> network,
  ) async {
    if (_projectId.isEmpty) {
      throw const WalletFlowError(
        'WalletConnect is unavailable in this build. A Reown project ID is required.',
      );
    }
    final id = int.tryParse(network['id']?.toString() ?? '');
    final rpc = Uri.tryParse(network['rpcUrl']?.toString() ?? '');
    if (id == null || id <= 0 || rpc == null || !rpc.isScheme('https')) {
      throw const WalletFlowError('The AVM network configuration is invalid.');
    }
    final chain = ReownAppKitModalNetworkInfo(
      name: network['name'] as String,
      chainId: 'eip155:$id',
      currency: network['symbol'] as String,
      rpcUrl: rpc.toString(),
      explorerUrl: 'https://www.avmscan.in/',
    );
    final existing = _modal;
    if (existing != null && _network == chain) return existing;
    if (existing != null) await _close();
    if (!context.mounted) {
      throw const WalletFlowError('The wallet screen was closed.');
    }

    ReownAppKitModalNetworks.removeSupportedNetworks('eip155');
    ReownAppKitModalNetworks.removeSupportedNetworks('solana');
    ReownAppKitModalNetworks.addSupportedNetworks('eip155', [chain, _ethereum]);
    final modal = ReownAppKitModal(
      context: context,
      projectId: _projectId,
      metadata: const PairingMetadata(
        name: 'AVM bazaar',
        description: 'Connect your AVM wallet to AVM bazaar.',
        url: 'https://www.avmbazaar.in/',
        icons: ['https://www.avmbazaar.in/assets/icon-192.png'],
        redirect: Redirect(
          native: 'avmbazaar://walletconnect',
          linkMode: false,
        ),
      ),
      enableAnalytics: false,
      // Connections end only when the customer disconnects.
      disconnectOnDispose: false,
      includedWalletIds: const {_safePalId},
      featuresConfig: FeaturesConfig(socials: const []),
      optionalNamespaces: {
        'eip155': RequiredNamespace(
          chains: [chain.chainId, _ethereum.chainId],
          methods: const [
            'personal_sign',
            'eth_sendTransaction',
            _switchChain,
            _addChain,
          ],
          events: const ['accountsChanged', 'chainChanged'],
        ),
      },
    );
    await modal.init();
    if (modal.appKit?.core.connectivity.isOnline.value == false) {
      // Started offline it would keep an empty wallet list, so start again next time.
      await modal.dispose();
      throw const WalletFlowError(
        'No internet connection. Check your connection and try again.',
      );
    }
    await modal.selectChain(chain);
    _modal = modal;
    _network = chain;
    _walletChain = null;
    modal.addListener(_updateLink);
    modal.onSessionEventEvent.subscribe((event) {
      if (event.name != 'chainChanged') return;
      _walletChain = chainNumber(event.data) ?? chainNumber(event.chainId);
      _updateLink();
    });
    return modal;
  }

  /// The wallet's address, on AVM if it shares one there.
  String? _approvedAddress({String? expectedAddress, bool avmOnly = false}) {
    final session = _modal?.session;
    final chain = _network;
    if (session == null || chain == null || !session.sessionService.isWC) {
      return null;
    }
    final prefix = '${chain.chainId}:';
    final accounts = session.getAccounts(namespace: 'eip155') ?? const [];
    for (final account in [
      ...accounts.where((account) => account.startsWith(prefix)),
      if (!avmOnly) ...accounts,
    ]) {
      final address = account.split(':').last;
      if (_addressFormat.hasMatch(address) &&
          (expectedAddress == null ||
              address.toLowerCase() == expectedAddress.toLowerCase())) {
        return address;
      }
    }
    return null;
  }

  /// Any wallet can scan the QR code or open a copied link, so the one that answered is checked too.
  bool get _isSafePal {
    final wallet = _modal?.session?.peer?.metadata;
    return [
      wallet?.name,
      wallet?.url,
      wallet?.redirect?.native,
      wallet?.redirect?.universal,
    ].any((text) => text?.toLowerCase().contains('safepal') ?? false);
  }

  /// Loads the wallet list, so the wallet screen opens straight away.
  Future<void> prepare(BuildContext context, Map<String, dynamic> network) =>
      _initialize(context, network);

  Future<String> connect(
    BuildContext context,
    Map<String, dynamic> network, {
    String? expectedAddress,
    bool qr = false,
  }) async {
    final modal = await _initialize(context, network);
    final existing = _approvedAddress(expectedAddress: expectedAddress);
    if (existing != null) return existing;
    if (modal.isConnected) await disconnect();
    await modal.selectChain(_network);
    _walletChain = null;
    await _answered(
      modal.openModalView(qr ? const ReownAppKitModalQRCodePage() : null),
    );

    if (!modal.isConnected) {
      throw const WalletFlowError('Wallet connection cancelled.');
    }
    if (!_isSafePal) {
      await disconnect();
      throw const WalletFlowError(
        'AVM bazaar works with the SafePal wallet only. Connect again with SafePal.',
      );
    }
    final address = _approvedAddress(expectedAddress: expectedAddress);
    if (address != null) return address;
    await disconnect();
    throw WalletFlowError(
      expectedAddress == null
          ? 'Your wallet did not share an account. Try again and choose one.'
          : 'Reconnect the same AVM wallet used for this order.',
    );
  }

  /// Waits for the wallet app's answer. The connection can die unnoticed while the phone is in that app,
  /// so coming back without an answer replaces it, which also collects an answer sent meanwhile.
  Future<T> _answered<T>(Future<T> answer) async {
    var waiting = true;
    final listener = AppLifecycleListener(
      onResume: () async {
        await Future<void>.delayed(const Duration(seconds: 4));
        if (!waiting) return;
        try {
          await _freshRelay();
        } on WalletFlowError {
          // Still offline. The next return to the app tries again.
        }
      },
    );
    try {
      return await answer;
    } finally {
      waiting = false;
      listener.dispose();
    }
  }

  /// Asks the wallet to switch to AVM, adding the network first if it does not have it. Afterwards
  /// [onNetwork] can still be false if the wallet added AVM without sharing it with this connection.
  Future<void> useNetwork() async {
    final modal = _modal;
    final chain = _network;
    final session = modal?.session;
    if (modal == null || chain == null || session == null) {
      throw const WalletFlowError('Reconnect your AVM wallet to continue.');
    }
    if (onNetwork) return;
    if (!_can(_addChain) && !_can(_switchChain)) {
      throw WalletFlowError(_addYourself(chain));
    }
    await _freshRelay();
    final approved = session.getApprovedChains(namespace: 'eip155') ?? const [];
    final from = hasNetwork
        ? chain.chainId
        : approved.isEmpty
        ? _ethereum.chainId
        : approved.first;
    Future<void> ask(String method, Map<String, dynamic> params) => _answered(
      modal.request(
        topic: session.topic,
        chainId: from,
        request: SessionRequestParams(method: method, params: [params]),
      ),
    );
    Future<void> change() => ask(_switchChain, {'chainId': chain.chainHexId});
    Future<void> add() => ask(_addChain, chain.toRawJson());
    try {
      if (hasNetwork && _can(_switchChain)) {
        try {
          await change();
        } catch (error) {
          // The network may have been removed from the wallet since it connected.
          if (_rejected(error) || !_can(_addChain)) rethrow;
          await add();
        }
      } else if (_can(_addChain)) {
        await add();
      } else {
        await change();
      }
    } catch (error) {
      throw WalletFlowError(
        _rejected(error)
            ? 'You need the AVM network to pay. Approve the change in your wallet to continue.'
            : _addYourself(chain),
      );
    }
    _walletChain = chainNumber(chain.chainId);
    // The wallet tells us about the new network separately.
    for (var i = 0; i < 20 && !hasNetwork; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    _updateLink();
  }

  static String _addYourself(ReownAppKitModalNetworkInfo chain) =>
      'Your wallet could not add the AVM network by itself. In your wallet, add a network with RPC ${chain.rpcUrl} and chain ID ${chainNumber(chain.chainId)}, then connect again.';

  static bool _rejected(Object error) =>
      error is JsonRpcError &&
      (const [4001, 5000, 5001, 5002, 5003].contains(error.code) ||
          RegExp(
            r'reject|cancel|denied|disapproved',
            caseSensitive: false,
          ).hasMatch(error.message ?? ''));

  Future<String> _request(
    String method,
    List<Object> params,
    String address,
  ) async {
    final modal = _modal;
    final chain = _network;
    if (modal == null ||
        chain == null ||
        _approvedAddress(expectedAddress: address, avmOnly: true) == null) {
      throw const WalletFlowError('Reconnect your AVM wallet to continue.');
    }
    final Object? result;
    try {
      result = await _answered(
        modal.request(
          topic: modal.session!.topic,
          chainId: chain.chainId,
          request: SessionRequestParams(method: method, params: params),
        ),
      );
    } catch (error) {
      if (!_rejected(error)) rethrow;
      throw const WalletFlowError('You declined the request in your wallet.');
    }
    if (result is! String) {
      throw const WalletFlowError('The wallet did not approve the request.');
    }
    return result;
  }

  Future<String> sign(String message, String address) {
    final hex = utf8.encode(message).map((byte) {
      return byte.toRadixString(16).padLeft(2, '0');
    }).join();
    return _request('personal_sign', ['0x$hex', address], address);
  }

  Future<String> send(Map<String, dynamic> transaction) async {
    final address = transaction['from'];
    if (address is! String || !_addressFormat.hasMatch(address)) {
      throw const WalletFlowError('The order has an invalid sender address.');
    }
    await _freshRelay();
    final hash = await _request('eth_sendTransaction', [transaction], address);
    if (!RegExp(r'^0x[0-9a-fA-F]{64}$').hasMatch(hash)) {
      throw const WalletFlowError(
        'The wallet returned an invalid payment hash.',
      );
    }
    return hash;
  }

  /// Replaces the WalletConnect connection. One left open while the phone was in another app can be dead
  /// without saying so, and a request sent on it is lost: the wallet opens with nothing to approve.
  Future<void> _freshRelay() async {
    final relay = _modal?.appKit?.core.relayClient;
    if (relay == null) return;
    try {
      await relay.disconnect();
      await relay.connect().timeout(const Duration(seconds: 15));
    } catch (_) {
      // Reported below.
    }
    if (!relay.isConnected) {
      throw const WalletFlowError(
        'Could not reach your wallet. Check your internet connection and try again.',
      );
    }
  }

  /// Opens the connected wallet app, so the customer can approve a waiting request.
  Future<bool> open() async {
    final redirect = _modal?.session?.peer?.metadata.redirect;
    for (final link in [redirect?.native, redirect?.universal]) {
      final uri = Uri.tryParse(link ?? '');
      if (uri == null || !uri.hasScheme) continue;
      try {
        if (await links.launchUrl(
          uri,
          mode: links.LaunchMode.externalApplication,
        )) {
          return true;
        }
      } catch (_) {
        // Try the next link.
      }
    }
    return false;
  }

  Future<void> disconnect() async {
    try {
      // A connection still being brought back must end too.
      await _starting?.timeout(const Duration(seconds: 10));
    } catch (_) {
      // Nothing was brought back.
    }
    final modal = _modal;
    if (modal != null && modal.isConnected) {
      await modal.disconnect();
      // It returns before the old connection is cleared, which would close a new one opened now.
      for (var i = 0; i < 50 && modal.isConnected; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    _walletChain = null;
    _updateLink();
  }

  Future<void> _close() async {
    final modal = _modal;
    _modal = null;
    _network = null;
    _walletChain = null;
    modal?.removeListener(_updateLink);
    await modal?.dispose();
  }

  Future<void> dispose() => _close();
}
