import 'dart:typed_data';

import 'package:pointycastle/asn1.dart';

typedef Bytes = Uint8List;
Bytes bytes(Iterable<int> values) => Uint8List.fromList(values.toList());
Bytes tlv(int tag, List<int> body) {
  final n = body.length;
  return bytes([
    tag,
    if (n < 128)
      n
    else if (n < 256) ...[
      129,
      n,
    ] else if (n < 65536) ...[
      130,
      n >> 8,
      n & 255,
    ] else ...[
      131,
      n >> 16,
      (n >> 8) & 255,
      n & 255,
    ],
    ...body,
  ]);
}

Bytes seq(List<List<int>> items) => tlv(48, items.expand((x) => x).toList());
Bytes setOf(List<int> item) => tlv(49, item);
Bytes octets(List<int> data) => tlv(4, data);
Bytes oid(String id) => ASN1ObjectIdentifier.fromIdentifierString(id).encode();
Bytes number(BigInt n) => ASN1Integer(n).encode();
Bytes algorithm(String id) => seq([
  oid(id),
  [5, 0],
]);
Bytes ber(int tag, List<int> content) => bytes([tag, 128, ...content, 0, 0]);

// Lector DER acotado. Solo se recorren los niveles necesarios del X.509 y PKCS#8.
class Node {
  final Bytes raw, value;
  int get tag => raw.first;
  Node._(this.raw, this.value);
  static Iterable<Node> read(Bytes data) sync* {
    var i = 0;
    while (i < data.length) {
      final start = i++;
      var n = data[i++];
      if (n >= 128) {
        final k = n - 128;
        if (k == 0 || k > 3) {
          throw const FormatException('Longitud DER inválida');
        }
        n = 0;
        for (var j = 0; j < k; j++) {
          n = n * 256 + data[i++];
        }
      }
      if (i + n > data.length) throw const FormatException('DER incompleto');
      yield Node._(
        Uint8List.sublistView(data, start, i + n),
        Uint8List.sublistView(data, i, i + n),
      );
      i += n;
    }
  }

  static Node parse(Bytes data) => read(data).single;
  List<Node> get children => read(value).toList();
  BigInt get integer {
    if (tag != 2 || value.length > 1025) {
      throw const FormatException('Entero inválido');
    }
    return ASN1Integer.fromBytes(raw).integer!;
  }

  String get id =>
      ASN1ObjectIdentifier.fromBytes(raw).objectIdentifierAsString!;
}
