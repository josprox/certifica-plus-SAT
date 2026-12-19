import 'dart:js_interop';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'keys.dart';

@JS('crypto.subtle')
external _Subtle? get _subtle;

extension type _KeyPair(JSObject _) implements JSObject {
  external JSObject get privateKey;
}

extension type _Subtle(JSObject _) implements JSObject {
  external JSPromise<_KeyPair> generateKey(
    JSAny algorithm,
    JSBoolean extractable,
    JSArray<JSString> usage,
  );
  external JSPromise<JSArrayBuffer> exportKey(JSString format, JSObject key);
}

// Only ephemeral sandbox keys. The native browser generates the RSA pair off
// the Flutter event loop. No taxpayer material is passed to this adapter.
Future<RSAPrivateKey> newDemoKey() async {
  final api = _subtle;
  if (api == null) {
    throw const FormatException(
      'Para firmar pruebas abre la app por HTTPS o en localhost.',
    );
  }
  final pair = await api
      .generateKey(
        {
          'name': 'RSASSA-PKCS1-v1_5',
          'modulusLength': 2048,
          'publicExponent': Uint8List.fromList([1, 0, 1]).toJS,
          'hash': 'SHA-256',
        }.jsify()!,
        true.toJS,
        ['sign'.toJS, 'verify'.toJS].toJS,
      )
      .toDart;
  final buffer = await api.exportKey('pkcs8'.toJS, pair.privateKey).toDart;
  final bytes = buffer.toDart.asUint8List();
  try {
    return parsePrivateKey(bytes);
  } finally {
    bytes.fillRange(0, bytes.length, 0);
  }
}
