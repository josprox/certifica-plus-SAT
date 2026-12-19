import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

import 'der.dart';
import 'keys.dart';

const uid = '2.5.4.45', serial = '2.5.4.5', email = '1.2.840.113549.1.9.1';
String stamp(DateTime t) => t
    .toIso8601String()
    .split('.')
    .first
    .replaceAll(RegExp('[-:]'), '')
    .replaceFirst('T', '_');

class PublicCertificate {
  late final String number;
  final Bytes raw;
  final Map<String, String> subject = {};
  late final Bytes issuerAndSerial, spki;
  late final DateTime start, end;
  String get rfc => (subject[uid] ?? '').split('/').first.trim();
  String get representative =>
      (subject[uid] ?? '').split('/').skip(1).join().trim();
  String get curp => (subject[serial] ?? '').split('/').first.trim();
  String get otherCurp =>
      (subject[serial] ?? '').split('/').skip(1).join().trim();
  String get name =>
      subject[rfc.length == 12 ? '2.5.4.10' : '2.5.4.3'] ??
      subject['2.5.4.3'] ??
      '';
  bool get valid =>
      !DateTime.now().isBefore(start) && DateTime.now().isBefore(end);
  static DateTime _date(Node n) {
    var s = ascii.decode(n.value);
    if (n.tag == 23) s = (int.parse(s.substring(0, 2)) >= 50 ? '19' : '20') + s;
    return DateTime.parse('${s.substring(0, 8)}T${s.substring(8)}');
  }

  PublicCertificate(Bytes raw) : this._read(raw, forSigning: false);
  PublicCertificate._read(this.raw, {required bool forSigning}) {
    try {
      final fields = Node.parse(raw).children.first.children;
      final i = fields.first.tag == 160 ? 1 : 0;
      if (fields[i].tag != 2) throw const FormatException();
      number = ascii.decode(fields[i].value, allowInvalid: true);
      issuerAndSerial = seq([fields[i + 2].raw, fields[i].raw]);
      final validity = fields[i + 3].children;
      start = _date(validity.first);
      end = _date(validity.last);
      for (final set in fields[i + 4].children) {
        for (final item in set.children) {
          final attr = item.children;
          final v = attr.last.value;
          subject[attr.first.id] =
              utf8.decode(v, allowMalformed: true).contains('�')
              ? latin1.decode(v)
              : utf8.decode(v);
        }
      }
      spki = fields[i + 5].raw;
      if (fields[i + 5].children.first.children.first.id != rsaId ||
          (forSigning && rfc.isEmpty)) {
        throw const FormatException();
      }
      if (!forSigning) return;
      for (final ext in fields.skip(i + 6).where((e) => e.tag == 163)) {
        for (final entry in ext.children.single.children) {
          final parts = entry.children;
          if (parts.first.id == '2.5.29.15') {
            final usage = Node.parse(parts.last.value).value[1];
            if ((usage & 0x18) != 0x18) {
              throw const FormatException(
                'Selecciona una e.firma, no un sello digital.',
              );
            }
          }
        }
      }
    } on FormatException catch (e) {
      if (e.message.startsWith('Selecciona')) rethrow;
      throw const FormatException('Certificado X.509 no compatible.');
    } catch (_) {
      throw const FormatException(
        'El archivo no es un certificado DER válido.',
      );
    }
  }
}

class Certificate extends PublicCertificate {
  Certificate(super.raw) : super._read(forSigning: true);

  void matchKey(RSAPrivateKey key) {
    if (base64.encode(publicInfo(key)) != base64.encode(spki)) {
      throw const FormatException('La llave no corresponde al certificado.');
    }
  }
}

Bytes request(
  RSAPrivateKey key,
  String identity,
  String personal,
  String mail, {
  String? branch,
  String? name,
}) {
  Bytes attr(String id, int tag, List<int> value) =>
      setOf(seq([oid(id), tlv(tag, value)]));
  final subject = seq([
    attr(uid, 19, latin1.encode(identity)),
    attr(serial, 19, latin1.encode(personal)),
    if (branch == null)
      attr(email, 22, ascii.encode(mail))
    else ...[
      attr(
        identity.split('/').first.trim().length == 13 ? '2.5.4.3' : '2.5.4.10',
        12,
        utf8.encode(name!),
      ),
      attr('2.5.4.11', 12, utf8.encode(branch)),
    ],
  ]);
  String hash(String s) =>
      base64.encode(sha1.convert(latin1.encode(identity + s)).bytes);
  final challenge = hash(
    branch == null ? base64.encode(randomBytes(21)) : hash(identity),
  );
  final info = seq([
    number(BigInt.zero),
    subject,
    publicInfo(key),
    tlv(
      160,
      seq([
        oid('1.2.840.113549.1.9.7'),
        setOf(tlv(19, ascii.encode(challenge))),
      ]),
    ),
  ]);
  return seq([
    info,
    algorithm('1.2.840.113549.1.1.5'),
    tlv(3, [0, ...sign(key, info)]),
  ]);
}

// CMS SignedData, encapsulado BER del generador de flujo de Certifica 4.10.
Bytes envelope(Certificate cert, RSAPrivateKey key, Bytes data, DateTime now) {
  cert.matchKey(key);
  final digest = algorithm('1.3.14.3.2.26'), type = oid('1.2.840.113549.1.7.1');
  Bytes attribute(int n, Bytes value) =>
      seq([oid('1.2.840.113549.1.9.$n'), setOf(value)]);
  final time = stamp(now.toUtc()).substring(2).replaceAll('_', '');
  final attrs = bytes([
    ...attribute(3, type),
    ...attribute(5, tlv(23, ascii.encode('${time}Z'))),
    ...attribute(4, octets(sha1.convert(data).bytes)),
  ]);
  final signer = seq([
    number(BigInt.one),
    cert.issuerAndSerial,
    digest,
    tlv(160, attrs),
    algorithm(rsaId),
    octets(sign(key, setOf(attrs))),
  ]);
  final chunks = BytesBuilder();
  for (int i = 0; i < data.length; i += 1000) {
    chunks.add(
      octets(data.sublist(i, i + 1000 > data.length ? data.length : i + 1000)),
    );
  }
  final content = ber(48, [...type, ...ber(160, ber(36, chunks.takeBytes()))]);
  final signed = ber(48, [
    ...number(BigInt.one),
    ...setOf(digest),
    ...content,
    ...ber(160, cert.raw),
    ...setOf(signer),
  ]);
  return ber(48, [...oid('1.2.840.113549.1.7.2'), ...ber(160, signed)]);
}
