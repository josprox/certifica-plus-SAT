import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';
import 'package:pointycastle/export.dart' show RSAPrivateKey;

import '../../../core/crypto/demo_key.dart'
    if (dart.library.js_interop) '../../../core/crypto/demo_key_web.dart';

import '../../../core/crypto/demo_certificate.dart';
import '../../../core/crypto/keys.dart';
import 'chain.dart';
import 'schema.dart';

const draftExample = '''{
  "Version": "4.0",
  "Fecha": "2025-04-01T10:00:00",
  "SubTotal": "100.00",
  "Moneda": "MXN",
  "Total": "100.00",
  "TipoDeComprobante": "I",
  "Exportacion": "01",
  "LugarExpedicion": "01000",
  "Emisor": {"Rfc":"AAA010101AAA","Nombre":"EJEMPLO LOCAL","RegimenFiscal":"601"},
  "Receptor": {"Rfc":"XAXX010101000","Nombre":"PUBLICO EN GENERAL","DomicilioFiscalReceptor":"01000","RegimenFiscalReceptor":"616","UsoCFDI":"S01"},
  "Conceptos": {"Concepto":[
    {"ClaveProdServ":"01010101","Cantidad":"1","ClaveUnidad":"E48","Descripcion":"Prueba local","ValorUnitario":"100.00","Importe":"100.00","ObjetoImp":"01"}
  ]}
}''';

const _ns = 'http://www.sat.gob.mx/cfd/4';
String draftXml(String source) {
  if (source.length > 1000000) {
    throw const FormatException(
      'El borrador supera el límite de un millón de caracteres.',
    );
  }
  final body = jsonDecode(source);
  if (body is! Map || body['Version'] != '4.0') {
    throw const FormatException('Se necesita un objeto de versión 4.0.');
  }
  final b = XmlBuilder();
  b.processing('xml', 'version="1.0" encoding="UTF-8"');
  b.comment(' BORRADOR LOCAL SIN VALIDEZ FISCAL ');
  void node(String tag, dynamic fields, int level) {
    if (level > 12 || fields is! Map) {
      throw const FormatException('Estructura de nodos no válida.');
    }
    final attrs = <String, String>{};
    final children = <String, List>{};
    for (final entry in fields.entries) {
      final key = entry.key as String;
      if (!RegExp(r'^[A-Z][A-Za-z0-9_]*$').hasMatch(key) ||
          {
            'Certificado',
            'NoCertificado',
            'Sello',
            'Complemento',
            'Addenda',
            'TimbreFiscalDigital',
          }.contains(key)) {
        throw FormatException('Campo reservado o inválido · $key');
      }
      final v = entry.value;
      if (v is String) {
        if (RegExp(r'[\x00-\x1f|]').hasMatch(v)) {
          throw FormatException('Carácter no permitido en $key');
        }
        attrs[key] = v;
      } else if (v is Map || v is List && v.isNotEmpty) {
        children[key] = v is List ? v : [v];
      } else {
        throw FormatException('Usa texto, objeto o lista de objetos en $key.');
      }
    }
    b.element(
      'cfdi:$tag',
      attributes: {if (level == 0) 'xmlns:cfdi': _ns, ...attrs},
      nest: () {
        for (final entry in children.entries) {
          for (final item in entry.value) {
            node(entry.key, item, level + 1);
          }
        }
      },
    );
  }

  node('Comprobante', body, 0);
  return b.buildDocument().toXmlString();
}

typedef DraftInput = (String, Uint8List, String, bool);
Future<String> prepareDraft(DraftInput args) async {
  if (!args.$4) return buildDraft(args);
  final (_, root) = _validated(args);
  return _sealDemo(root, args.$3, await newDemoKey());
}

String buildDraft(DraftInput args) {
  final (draft, root) = _validated(args);
  if (!args.$4) return draft;
  return _sealDemo(root, args.$3, generateKey());
}

(String, XmlElement) _validated(DraftInput args) {
  final draft = draftXml(args.$1);
  final root = readFiscalXml(utf8.encode(draft));
  root.setAttribute('NoCertificado', demoSerial);
  root.setAttribute('Certificado', 'AA==');
  root.setAttribute('Sello', 'AA==');
  final issues = SchemaRules(args.$2).check(root);
  if (issues.isNotEmpty) throw FormatException(issues.take(4).join('\n'));
  return (draft, root);
}

String _sealDemo(XmlElement root, String rules, RSAPrivateKey key) {
  root.setAttribute('Certificado', base64.encode(demoCertificate(key)));
  final original = ChainRules(rules).generate(root);
  root.setAttribute(
    'Sello',
    base64.encode(demoSignSha256(key, utf8.encode(original))),
  );
  if (!checkSeal(root, original).startsWith('Firma verificada')) {
    throw const FormatException('No se verificó el sello de prueba.');
  }
  return root.document!.toXmlString();
}

// Fixed offline exercise only. No taxpayer-supplied XML or keys are accepted.
Future<(Uint8List, Uint8List)> prepareStamp((Uint8List, String) assets) async {
  final xml = await prepareDraft((draftExample, assets.$1, assets.$2, true));
  return _stamp(xml, assets.$2, await newDemoKey());
}

(Uint8List, Uint8List) simulatedStamp((Uint8List, String) assets) => _stamp(
  buildDraft((draftExample, assets.$1, assets.$2, true)),
  assets.$2,
  generateKey(),
);

(Uint8List, Uint8List) _stamp(
  String xml,
  String rules,
  RSAPrivateKey authority,
) {
  const serial = '00000000000000000001';
  final root = readFiscalXml(utf8.encode(xml));
  final cert = demoCertificate(authority, serial: serial);
  final b = XmlBuilder();
  b.element(
    'cfdi:Complemento',
    attributes: {'xmlns:cfdi': _ns},
    nest: () {
      b.element(
        'tfd:TimbreFiscalDigital',
        attributes: {
          'xmlns:tfd': 'http://www.sat.gob.mx/TimbreFiscalDigital',
          'Version': '1.1',
          'UUID': '00000000-0000-4000-8000-000000000001',
          'FechaTimbrado': '2025-04-01T10:01:00',
          'RfcProvCertif': 'AAA010101AAA',
          'Leyenda': 'SIMULACION LOCAL SIN VALIDEZ FISCAL',
          'SelloCFD': root.getAttribute('Sello')!,
          'NoCertificadoSAT': serial,
        },
      );
    },
  );
  final complement = XmlDocument.parse(b.buildDocument().toXmlString())
      .rootElement
      .copy();
  final stamp = complement.childElements.single;
  final chain = ChainRules(rules).generate(stamp);
  stamp.setAttribute(
    'SelloSAT',
    base64.encode(demoSignSha256(authority, utf8.encode(chain))),
  );
  root.children.add(complement);
  return (utf8.encode(root.document!.toXmlString()), cert);
}
