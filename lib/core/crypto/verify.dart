import 'dart:convert';

import 'package:archive/archive.dart' show ZipDecoder, getCrc32;
import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

import 'certifica.dart';
import 'der.dart';
import 'keys.dart';

void _check(bool condition) {
  if (!condition) {
    throw const FormatException(
      'La firma o la estructura del archivo no es válida.',
    );
  }
}

bool _same(List<int> a, List<int> b) => base64.encode(a) == base64.encode(b);
void _verify(
  Bytes spki,
  Bytes data,
  Bytes signature, {
  bool useSha256 = false,
}) {
  final info = Node.parse(spki).children;
  _check(
    info.first.children.first.id == rsaId &&
        info.last.tag == 3 &&
        info.last.value.first == 0,
  );
  final pub = Node.parse(info.last.value.sublist(1)).children;
  final n = pub.first.integer, e = pub.last.integer;
  _check(
    pub.length == 2 &&
        n.bitLength >= 1024 &&
        n.bitLength <= 4096 &&
        e == BigInt.from(65537),
  );
  final verifier =
      (useSha256
            ? RSASigner(SHA256Digest(), '0609608648016503040201')
            : RSASigner(SHA1Digest(), '06052b0e03021a'))
        ..init(false, PublicKeyParameter<RSAPublicKey>(RSAPublicKey(n, e)));
  _check(verifier.verifySignature(data, RSASignature(signature)));
}

/// Only checks the issuer DN and the SHA256/RSA signature of one certificate.
/// It does not perform trust path, purpose, expiry or revocation checks.
bool signedByReference(PublicCertificate leaf, PublicCertificate issuer) {
  final parts = Node.parse(leaf.raw).children;
  final tbs = parts.first.children;
  final start = tbs.first.tag == 160 ? 1 : 0;
  final ca = Node.parse(issuer.raw).children.first.children;
  final subject = ca[ca.first.tag == 160 ? 5 : 4];
  if (!_same(tbs[start + 2].raw, subject.raw)) {
    return false;
  }
  _check(
    parts.length == 3 &&
        parts.first.tag == 48 &&
        parts[1].children.first.id == '1.2.840.113549.1.1.11' &&
        _same(parts[1].raw, tbs[start + 1].raw) &&
        parts.last.tag == 3 &&
        parts.last.value.first == 0,
  );
  _verify(
    issuer.spki,
    parts.first.raw,
    parts.last.value.sublist(1),
    useSha256: true,
  );
  return true;
}

void verifyDigitalSeal(
  PublicCertificate certificate,
  String original,
  String signature,
) {
  _verify(
    certificate.spki,
    utf8.encode(original),
    base64.decode(signature.replaceAll(RegExp(r'\s'), '')),
    useSha256: true,
  );
}

enum RequestKind { identity, seal }

String verifyRequest(Bytes csr, {Bytes? publicKey, RequestKind? expected}) {
  final parts = Node.parse(csr).children;
  final info = parts.first.children;
  _check(
    parts.length == 3 &&
        info.length == 4 &&
        info.first.integer == BigInt.zero &&
        info.last.tag == 160,
  );
  _check(
    parts[1].children.first.id == '1.2.840.113549.1.1.5' &&
        parts.last.tag == 3 &&
        parts.last.value.first == 0,
  );
  if (publicKey != null) _check(_same(info[2].raw, publicKey));
  _verify(info[2].raw, parts.first.raw, parts.last.value.sublist(1));
  final subject = info[1].children
      .map((set) => set.children.single.children)
      .toList();
  _check(subject.first.first.id == uid && subject[1].first.id == serial);
  final identity = latin1.decode(subject.first.last.value);
  if (subject.length == 3) {
    _check(expected != RequestKind.seal && subject.last.first.id == email);
  } else {
    final length = identity.split('/').first.trim().length;
    _check(
      expected != RequestKind.identity &&
          subject.length == 4 &&
          (length == 12 || length == 13) &&
          subject[2].first.id == (length == 12 ? '2.5.4.10' : '2.5.4.3') &&
          subject[2].last.value.isNotEmpty &&
          subject[3].first.id == '2.5.4.11' &&
          subject[3].last.value.isNotEmpty,
    );
  }
  return identity;
}

Bytes checkedKey(RSAPrivateKey key, String password, Bytes request) {
  final encrypted = encryptKey(key, password);
  final restored = decryptKey(encrypted, password);
  verifyRequest(request, publicKey: publicInfo(restored));
  return encrypted;
}

// Solo admite los contenedores de longitud indefinida que usa Certifica.
// No transforma los bytes DER firmados.
Bytes _unwrap(Bytes data) {
  var pos = 0;
  Bytes read(int depth) {
    _check(depth <= 8 && pos + 2 <= data.length);
    final tag = data[pos];
    if (data[pos + 1] != 128) {
      final value = Node.read(Bytes.sublistView(data, pos)).first.raw;
      pos += value.length;
      return value;
    }
    _check(tag == 48 || tag == 160 || tag == 36);
    pos += 2;
    final children = <int>[];
    while (pos + 2 <= data.length && (data[pos] != 0 || data[pos + 1] != 0)) {
      children.addAll(read(depth + 1));
    }
    _check(pos + 2 <= data.length);
    pos += 2;
    return tlv(tag, children);
  }

  final result = read(0);
  _check(pos == data.length);
  return result;
}

({Certificate signer, Bytes content}) verifyEnvelope(Bytes input) {
  final root = Node.parse(_unwrap(input)).children;
  _check(
    root.length == 2 &&
        root.first.id == '1.2.840.113549.1.7.2' &&
        root.last.tag == 160,
  );
  final signed = root.last.children.single.children;
  _check(
    signed.length == 5 &&
        signed.first.integer == BigInt.one &&
        signed[1].children.single.children.first.id == '1.3.14.3.2.26',
  );
  final encapsulated = signed[2].children;
  _check(
    encapsulated.first.id == '1.2.840.113549.1.7.1' &&
        encapsulated.last.tag == 160,
  );
  final chunks = encapsulated.last.children.single;
  _check(chunks.tag == 36 || chunks.tag == 4);
  final content = chunks.tag == 4
      ? chunks.value
      : bytes(
          chunks.children.expand((n) {
            _check(n.tag == 4);
            return n.value;
          }),
        );
  final cert = Certificate(signed[3].children.single.raw);
  final signer = signed[4].children.single.children;
  _check(
    signer.length == 6 &&
        signer.first.integer == BigInt.one &&
        _same(signer[1].raw, cert.issuerAndSerial),
  );
  _check(
    signer[2].children.first.id == '1.3.14.3.2.26' &&
        signer[3].tag == 160 &&
        signer[4].children.first.id == rsaId &&
        signer.last.tag == 4,
  );
  final attrs = signer[3].children;
  _check(attrs.length == 3);
  final values = {
    for (final a in attrs) a.children.first.id: a.children.last.children.single,
  };
  _check(
    values['1.2.840.113549.1.9.3']?.id == encapsulated.first.id &&
        values['1.2.840.113549.1.9.5']?.tag == 23,
  );
  _check(
    _same(values['1.2.840.113549.1.9.4']!.value, sha1.convert(content).bytes),
  );
  _verify(cert.spki, setOf(signer[3].value), signer.last.value);
  return (signer: cert, content: content);
}

Bytes checkedEnvelope(
  Certificate certificate,
  RSAPrivateKey key,
  Bytes payload,
  DateTime time,
) {
  final output = envelope(certificate, key, payload, time);
  final verified = verifyEnvelope(output);
  _check(
    _same(verified.content, payload) &&
        _same(verified.signer.raw, certificate.raw),
  );
  return output;
}

int verifySealRequests(Bytes payload, String signerRfc) {
  _check(
    payload.length <= 65536 &&
        payload.length >= 4 &&
        payload[0] == 80 &&
        payload[1] == 75 &&
        payload[2] == 3 &&
        payload[3] == 4,
  );
  final decoder = ZipDecoder();
  final files = decoder.decodeBytes(payload);
  _check(
    files.isNotEmpty &&
        files.length <= 30 &&
        decoder.directory.fileHeaders.length == files.length,
  );
  final names = <String>{};
  for (final file in files) {
    final name = file.name.toLowerCase();
    _check(
      file.isFile &&
          !file.isSymbolicLink &&
          name.endsWith('.req') &&
          !name.contains('/') &&
          !name.contains('\\') &&
          names.add(name) &&
          file.size > 0 &&
          file.size <= 8192,
    );
    final csr = file.content;
    _check(csr.length == file.size && getCrc32(csr) == file.crc32);
    final identity = verifyRequest(csr, expected: RequestKind.seal);
    _check(identity.split('/').first.trim() == signerRfc);
  }
  return files.length;
}

String inspectSeals(Bytes input) {
  final signed = verifyEnvelope(input);
  final count = verifySealRequests(signed.content, signed.signer.rfc);
  return 'Firma del sobre correcta. Firmante ${signed.signer.rfc}. Solicitudes internas verificadas: $count. No se consultó al SAT.';
}

String inspectRenewal(Bytes input) {
  try {
    _check(input.length <= 65536);
    final result = verifyEnvelope(input);
    final subject = verifyRequest(
      result.content,
      expected: RequestKind.identity,
    ).split(' / ');
    final signer = result.signer.rfc;
    _check(
      subject.first == signer ||
          (subject.first.length == 12 &&
              subject.length == 2 &&
              subject.last == signer),
    );
    return 'Solicitud de ${subject.first} · Firmante $signer. Ambas firmas son correctas. Falta validar la vigencia y el estado ante el SAT.';
  } catch (_) {
    throw const FormatException(
      'No se pudo verificar el .ren de Certifica 4.10. Revisa el archivo antes de presentarlo.',
    );
  }
}
