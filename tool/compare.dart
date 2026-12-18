import 'dart:io';

import 'package:sat_certifica/core/crypto/verify.dart';

import 'dart:convert';

import 'package:sat_certifica/core/crypto/keys.dart';
import 'package:sat_certifica/core/crypto/certifica.dart';
import 'package:sat_certifica/core/crypto/der.dart';

void main() {
  Bytes load(String file) => File('build/ref/$file').readAsBytesSync();
  final k = decryptKey(load('java.key'), 'Prueba123!');
  final cert = Certificate(load('java.cer'));
  final req = request(
    k,
    cert.rfc,
    cert.curp,
    '',
    branch: 'Centro',
    name: 'PRUEBA',
  );
  final ren = load('java.ren');
  final time = RegExp(r'\d{12}Z').allMatches(latin1.decode(ren)).last.group(0)!;
  final date = DateTime.parse('20${time.substring(0, 6)}T${time.substring(6)}');
  final output = envelope(cert, k, load('java.req'), date);
  void check(String label, Bytes a, Bytes b) {
    if (base64.encode(a) != base64.encode(b)) {
      int i = 0;
      while (i < a.length && i < b.length && a[i] == b[i]) {
        i++;
      }
      throw StateError(
        '$label difiere en $i, longitudes ${a.length} y ${b.length}',
      );
    }
    stdout.writeln('$label idéntico, ${a.length} bytes');
  }

  check('CSD', req, load('sello.req'));
  check('CMS', output, ren);
  final javaSdg = load('java.sdg');
  final embedded = verifyEnvelope(javaSdg);
  final stamp = RegExp(r'\d{12}Z')
      .allMatches(latin1.decode(javaSdg))
      .last
      .group(0)!;
  final signedAt = DateTime.parse(
    '20${stamp.substring(0, 6)}T${stamp.substring(6)}',
  );
  check(
    'CMS de SDG con ZIP de Java',
    envelope(cert, k, embedded.content, signedAt),
    javaSdg,
  );
  final javaInfo = Node.parse(load('java.req')).children.first.children;
  final dartInfo = Node.parse(
    request(k, cert.rfc, cert.curp, 'demo@example.org'),
  ).children.first.children;
  check('Subject de e.firma', javaInfo[1].raw, dartInfo[1].raw);
  check('Clave pública de e.firma', javaInfo[2].raw, dartInfo[2].raw);
  check(
    'OID del desafío',
    javaInfo[3].children.single.children.first.raw,
    dartInfo[3].children.single.children.first.raw,
  );
  stdout.writeln(inspectRenewal(ren));
  for (final offset in [100, ren.length - 12]) {
    final corrupt = bytes(ren);
    corrupt[offset] ^= 1;
    try {
      inspectRenewal(corrupt);
      throw StateError('Se aceptó una modificación en $offset');
    } on FormatException {
      stdout.writeln('Alteración rechazada en $offset');
    }
  }
  File('build/ref/dart.key').writeAsBytesSync(encryptKey(k, 'Prueba123!'));
}
