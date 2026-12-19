import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../../core/crypto/certifica.dart';
import '../../../core/crypto/verify.dart';
import 'issuer_check.dart';

const stampName =
    '{http://www.sat.gob.mx/TimbreFiscalDigital}TimbreFiscalDigital';
String expanded(XmlElement e) => '{${e.name.namespaceUri}}${e.name.local}';

XmlElement readFiscalXml(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
    throw const FormatException('Selecciona un XML de hasta 5 MB.');
  }
  final xml = utf8.decode(bytes);
  if (xml.contains('<!DOCTYPE') || xml.contains('<!ENTITY')) {
    throw const FormatException('El XML contiene declaraciones no admitidas.');
  }
  final root = XmlDocument.parse(xml.replaceAll(RegExp(r'\r\n?'), '\n'))
      .rootElement;
  final expected = switch (root.getAttribute('Version')) {
    '4.0' => '{http://www.sat.gob.mx/cfd/4}Comprobante',
    '3.3' => '{http://www.sat.gob.mx/cfd/3}Comprobante',
    '2.0' => '{http://www.sat.gob.mx/esquemas/retencionpago/2}Retenciones',
    '1.1' => stampName,
    _ => null,
  };
  if (expanded(root) != expected) {
    throw const FormatException(
      'Selecciona CFDI 3.3 o 4.0, retenciones 2.0 o timbre 1.1.',
    );
  }
  return root;
}

class ChainRules {
  ChainRules(String json) : tables = jsonDecode(json);
  final Map<String, dynamic> tables;
  static final _space = RegExp(r'[ \t\r\n]+');
  String generate(XmlElement root) {
    final table = tables[root.getAttribute('Version')] as Map?;
    if (table == null) throw const FormatException('Versión sin plantilla.');
    final out = StringBuffer('|');
    void run(XmlElement e, List actions, int depth) {
      if (depth > 96 || out.length > 10000000) {
        throw const FormatException(
          'El XML excede los límites de procesamiento.',
        );
      }
      for (final action in actions) {
        final path = (action[1] as List).cast<String>();
        Iterable<XmlElement> items = [e];
        String? attribute;
        var descendants = false;
        for (final part in path) {
          if (part == '.') continue;
          if (part == '') {
            descendants = true;
            continue;
          }
          if (part.startsWith('@')) {
            attribute = part.substring(1);
            break;
          }
          final deep = descendants;
          items = items
              .expand(
                (x) => deep
                    ? x.descendants.whereType<XmlElement>()
                    : x.childElements,
              )
              .where((x) => part == '*' || expanded(x) == part);
          descendants = false;
        }
        switch (action[0]) {
          case 'required':
          case 'optional':
            final value = attribute == null
                ? items.firstOrNull?.innerText
                : items.firstOrNull?.getAttribute(attribute);
            if (value != null || action[0] == 'required') {
              var normalized = (value ?? '').replaceAll(_space, ' ');
              if (normalized.startsWith(' ')) {
                normalized = normalized.substring(1);
              }
              if (normalized.endsWith(' ')) {
                normalized = normalized.substring(0, normalized.length - 1);
              }
              out.write('|$normalized');
            }
          case 'if':
            if (items.isNotEmpty) run(e, action[2], depth + 1);
          case 'for-each':
            for (final child in items) {
              run(child, action[2], depth + 1);
            }
          case 'apply-templates':
            for (final child in items) {
              final name = expanded(child);
              if (name == stampName) continue;
              // Retenciones 2.0 applies the default XSLT text rule before
              // emitting the attributes inline in the enclosing for-each.
              if (name ==
                      '{http://www.sat.gob.mx/esquemas/retencionpago/2}ImpRetenidos' &&
                  identical(child, e) &&
                  child.childElements.isEmpty) {
                out.write(child.innerText);
                continue;
              }
              final template = table[name];
              if (template == null) {
                throw FormatException(
                  'Sin plantilla para ${child.name.local}.',
                );
              }
              run(child, template, depth + 1);
            }
          default:
            throw const FormatException('Regla no compatible.');
        }
      }
    }

    final template = table[expanded(root)];
    if (template == null) {
      throw const FormatException(
        'No hay plantilla para el documento y la versión indicados.',
      );
    }
    run(root, template, 0);
    return '$out||';
  }
}

class AuditResult {
  const AuditResult(
    this.original,
    this.seal,
    this.stamp,
    this.stampSeal,
    this.serial, {
    this.issuerChecks = const [],
    this.stampChecks = const [],
  });
  final List<String> issuerChecks, stampChecks;
  final String original, seal;
  final String? stamp, stampSeal, serial;
}

String checkSeal(XmlElement node, String original, {Uint8List? authority}) {
  final sat = expanded(node) == stampName;
  final signature = node.getAttribute(sat ? 'SelloSAT' : 'Sello');
  if (signature == null || signature.isEmpty) return 'Falta el sello';
  if (sat && authority == null) {
    return 'Sin verificar · importa el certificado SAT del timbre';
  }
  try {
    final cert = PublicCertificate(
      authority ??
          base64.decode(
            (node.getAttribute('Certificado') ?? '').replaceAll(
              RegExp(r'\s'),
              '',
            ),
          ),
    );
    if (cert.number !=
        node.getAttribute(sat ? 'NoCertificadoSAT' : 'NoCertificado')) {
      return 'El número de certificado difiere';
    }
    verifyDigitalSeal(cert, original, signature);
    return 'Firma verificada con el certificado proporcionado';
  } catch (_) {
    return 'No se pudo verificar la firma con este certificado';
  }
}

AuditResult auditWithReferences(
  (Uint8List, String, Uint8List?, String) input,
) => auditXml((
  input.$1,
  input.$2,
  input.$3,
), references: IssuerReferences(input.$4));

AuditResult auditXml(
  (Uint8List, String, Uint8List?) input, {
  IssuerReferences? references,
}) {
  final root = readFiscalXml(input.$1);
  final rules = ChainRules(input.$2);
  final original = rules.generate(root);
  final single = expanded(root) == stampName;
  final stamps = single
      ? [root]
      : root
            .findElements('Complemento', namespaceUri: root.name.namespaceUri)
            .expand((e) => e.childElements)
            .where((e) => expanded(e) == stampName)
            .toList();
  if (stamps.length > 1) {
    throw const FormatException('El documento tiene más de un timbre.');
  }
  final stamp = stamps.firstOrNull;
  final chain = stamp == null ? null : rules.generate(stamp);
  final matches =
      single || stamp?.getAttribute('SelloCFD') == root.getAttribute('Sello');
  return AuditResult(
    original,
    single ? 'Timbre independiente' : checkSeal(root, original),
    chain,
    stamp == null
        ? null
        : !matches
        ? 'SelloCFD no coincide con el comprobante'
        : checkSeal(stamp, chain!, authority: input.$3),
    stamp?.getAttribute('NoCertificadoSAT'),
    issuerChecks: single ? const [] : references?.inspect(root) ?? const [],
    stampChecks: stamp == null || input.$3 == null || !matches
        ? const []
        : references?.inspect(stamp, stampCertificate: input.$3) ?? const [],
  );
}
