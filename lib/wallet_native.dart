import 'package:flutter/services.dart';

bool get browserWalletAvailable => false;

Future<String> connectBrowserWallet(Map<String, dynamic> network) async =>
    throw UnsupportedError('A browser wallet is unavailable.');

Future<String> signWalletChallenge(String message, String address) async =>
    throw UnsupportedError('A browser wallet is unavailable.');

Future<String> sendWalletPayment(
  Map<String, dynamic> network,
  Map<String, dynamic> transaction,
) async => throw UnsupportedError('A browser wallet is unavailable.');

Future<void> exportCsv(String contents, String filename) =>
    Clipboard.setData(ClipboardData(text: contents));
