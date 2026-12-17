export 'wallet_native.dart' if (dart.library.js_interop) 'wallet_web.dart';
export 'wallet_connect_stub.dart'
    if (dart.library.io) 'wallet_connect_mobile.dart';

/// The wallet app's connection on this phone.
enum WalletLink {
  /// No wallet is connected here.
  none,

  /// Looking for the connection kept from last time.
  checking,

  /// Connected, but on another network or without AVM.
  otherNetwork,
  ready,
}

/// The chain number in 4567, '4567', '0x11d7' or 'eip155:4567', or null.
int? chainNumber(Object? value) {
  if (value is num) return value.toInt();
  if (value is! String) return null;
  final text = value.split(':').last.trim().toLowerCase();
  return text.startsWith('0x')
      ? int.tryParse(text.substring(2), radix: 16)
      : int.tryParse(text);
}

class WalletFlowError implements Exception {
  const WalletFlowError(this.message);
  final String message;
}
