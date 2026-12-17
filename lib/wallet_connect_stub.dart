import 'package:flutter/widgets.dart';

import 'wallet.dart' show WalletLink;

Widget walletConnectTheme(Widget child) => child;

class MobileWallet {
  bool get supported => false;
  final link = ValueNotifier(WalletLink.none);
  bool get onNetwork => false;
  bool get hasNetwork => false;

  void restore(
    BuildContext context,
    Map<String, dynamic> network,
    String owner,
  ) {}

  void forgetOwner() {}

  Future<void> useNetwork() async =>
      throw UnsupportedError('WalletConnect requires a mobile device.');

  Future<void> prepare(
    BuildContext context,
    Map<String, dynamic> network,
  ) async => throw UnsupportedError('WalletConnect requires a mobile device.');

  Future<String> connect(
    BuildContext context,
    Map<String, dynamic> network, {
    String? expectedAddress,
    bool qr = false,
  }) async => throw UnsupportedError('WalletConnect requires a mobile device.');

  Future<String> sign(String message, String address) async =>
      throw UnsupportedError('WalletConnect requires a mobile device.');

  Future<String> send(Map<String, dynamic> transaction) async =>
      throw UnsupportedError('WalletConnect requires a mobile device.');

  Future<bool> open() async => false;

  Future<void> disconnect() async {}

  Future<void> dispose() async {}
}
