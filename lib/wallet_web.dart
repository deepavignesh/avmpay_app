import 'dart:js_interop';

@JS('avmWallet')
external _Wallet? get _wallet;

extension type _Wallet(JSObject _) implements JSObject {
  external JSBoolean get available;
  external JSPromise<JSString> connect(
    String id,
    String name,
    String rpc,
    int decimals,
  );
  external JSPromise<JSString> sign(String message, String address);
  external JSPromise<JSString> send(
    String id,
    String name,
    String rpc,
    int decimals,
    String from,
    String to,
    String value,
    String data,
  );
  external void saveCsv(String contents, String name);
}

bool get browserWalletAvailable => _wallet?.available.toDart ?? false;

Future<String> connectBrowserWallet(Map<String, dynamic> network) async =>
    (await _wallet!
            .connect(
              network['id'],
              network['name'],
              network['rpcUrl'],
              network['decimals'],
            )
            .toDart)
        .toDart;

Future<String> signWalletChallenge(String message, String address) async =>
    (await _wallet!.sign(message, address).toDart).toDart;

Future<String> sendWalletPayment(
  Map<String, dynamic> network,
  Map<String, dynamic> transaction,
) async =>
    (await _wallet!
            .send(
              network['id'],
              network['name'],
              network['rpcUrl'],
              network['decimals'],
              transaction['from'],
              transaction['to'],
              transaction['value'],
              transaction['data'],
            )
            .toDart)
        .toDart;

Future<void> exportCsv(String contents, String filename) async =>
    _wallet!.saveCsv(contents, filename);
