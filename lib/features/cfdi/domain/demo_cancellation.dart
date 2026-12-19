import 'dart:convert';

import 'package:pointycastle/export.dart';
import 'package:xml/xml.dart';

import '../../../core/crypto/demo_certificate.dart';
import '../../../core/crypto/keys.dart';
import '../../../core/crypto/demo_key.dart'
    if (dart.library.js_interop) '../../../core/crypto/demo_key_web.dart';
import 'cancellation.dart';
import 'receiver_reply.dart';

Future<String> demoCancellation(CancellationInput data) =>
    _signed(cancellationDraft(data));

Future<ReplyDraft> demoReply(ReplyInput data) async {
  final r = receiverReply(data);
  return (
    accepted: r.accepted,
    rejected: r.rejected,
    xml: await _signed(r.xml),
  );
}

const _ds = 'http://www.w3.org/2000/09/xmldsig#';
const _extra =
    ' xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"';

// Only called with our own freshly generated drafts. In this closed vocabulary
// names are unprefixed, attributes are RFCs, dates, UUIDs and reason codes,
// and text nodes contain only UUIDs or fixed choices. Never accept arbitrary XML.
String _body(XmlElement root) {
  final out = StringBuffer();
  void write(XmlElement e) {
    final name = e.name.local;
    out.write('<$name');
    if (identical(e, root)) {
      out.write(' xmlns="${root.name.namespaceUri}"$_extra');
    }
    final attrs = e.attributes.where((a) => a.name.local != 'xmlns').toList()
      ..sort((a, b) => a.name.local.compareTo(b.name.local));
    for (final a in attrs) {
      out.write(' ${a.name.local}="${a.value.replaceAll('&', '&amp;')}"');
    }
    out.write('>');
    for (final child in e.children) {
      if (child is XmlElement) {
        write(child);
      } else if (child is XmlText && child.value.trim().isNotEmpty) {
        out.write(child.value);
      }
    }
    out.write('</$name>');
  }

  write(root);
  return out.toString();
}

// Legacy profile from the satcfdi cancellation fixtures, sandbox only.
Future<String> _signed(String draft) async {
  final root = XmlDocument.parse(draft).rootElement;
  final body = _body(root);
  final digest = base64.encode(SHA1Digest().process(utf8.encode(body)));
  const methods =
      '<CanonicalizationMethod Algorithm="http://www.w3.org/TR/2001/REC-xml-c14n-20010315"></CanonicalizationMethod>'
      '<SignatureMethod Algorithm="${_ds}rsa-sha1"></SignatureMethod>'
      '<Reference URI=""><Transforms><Transform Algorithm="${_ds}enveloped-signature"></Transform></Transforms>'
      '<DigestMethod Algorithm="${_ds}sha1"></DigestMethod>';
  final info =
      '$methods<DigestValue>$digest</DigestValue></Reference></SignedInfo>';
  final canonical = utf8.encode('<SignedInfo xmlns="$_ds"$_extra>$info');
  final key = await newDemoKey();
  final sig = sign(key, canonical);
  final verifier = RSASigner(SHA1Digest(), '06052b0e03021a')
    ..init(
      false,
      PublicKeyParameter<RSAPublicKey>(
        RSAPublicKey(key.modulus!, key.publicExponent!),
      ),
    );
  if (!verifier.verifySignature(canonical, RSASignature(sig))) {
    throw const FormatException('Falló la firma temporal.');
  }
  final serial = BigInt.parse(
    ascii.encode(demoSerial).map((b) => b.toRadixString(16)).join(),
    radix: 16,
  );
  final certificate = base64.encode(demoCertificate(key));
  final signature =
      '<Signature xmlns="$_ds"><SignedInfo>$info'
      '<SignatureValue>${base64.encode(sig)}</SignatureValue>'
      '<KeyInfo><X509Data><X509IssuerSerial><X509IssuerName>CN=$demoName</X509IssuerName>'
      '<X509SerialNumber>$serial</X509SerialNumber></X509IssuerSerial>'
      '<X509Certificate>$certificate</X509Certificate></X509Data></KeyInfo></Signature>';
  final split = body.lastIndexOf('</');
  return '<?xml version="1.0" encoding="UTF-8"?><!-- $demoName -->${body.substring(0, split)}$signature${body.substring(split)}';
}
