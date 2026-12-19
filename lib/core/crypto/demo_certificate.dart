import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'der.dart';
import 'keys.dart';

const demoName = 'DEMO LOCAL SIN VALIDEZ FISCAL';
const demoSerial = '00000000000000000000';

Uint8List demoSignSha256(RSAPrivateKey key, Uint8List data) {
  final signer = RSASigner(SHA256Digest(), '0609608648016503040201')
    ..init(true, PrivateKeyParameter<RSAPrivateKey>(key));
  return signer.generateSignature(data).bytes;
}

// Ephemeral self-signed certificate for the local exercise only.
Uint8List demoCertificate(RSAPrivateKey key, {String serial = demoSerial}) {
  final alg = algorithm('1.2.840.113549.1.1.11');
  final name = seq([
    setOf(seq([oid('2.5.4.3'), tlv(12, utf8.encode(demoName))])),
  ]);
  final info = seq([
    tlv(2, ascii.encode(serial)),
    alg,
    name,
    seq([
      tlv(23, ascii.encode('240101000000Z')),
      tlv(23, ascii.encode('300101000000Z')),
    ]),
    name,
    publicInfo(key),
  ]);
  return seq([
    info,
    alg,
    tlv(3, [0, ...demoSignSha256(key, info)]),
  ]);
}
