import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../domain/cfdi.dart';

const maxInvoiceBytes = 5 * 1024 * 1024;

Cfdi readInvoice(Uint8List bytes) => readInvoiceDocument(bytes).invoice;
({Cfdi invoice, XmlElement root}) readInvoiceDocument(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > maxInvoiceBytes) {
    throw const LookupFailure(
      'Selecciona un XML de hasta 5 MB que tenga contenido.',
    );
  }
  try {
    final source = utf8.decode(bytes);
    if (source.contains('<!DOCTYPE') || source.contains('<!ENTITY')) {
      throw const FormatException();
    }
    final root = XmlDocument.parse(source).rootElement;
    final ns = switch (root.getAttribute('Version')) {
      '4.0' => 'http://www.sat.gob.mx/cfd/4',
      '3.3' => 'http://www.sat.gob.mx/cfd/3',
      _ => null,
    };
    if (ns == null ||
        root.name.namespaceUri != ns ||
        root.name.local != 'Comprobante') {
      throw const LookupFailure('Elige un comprobante CFDI 4.0 o 3.3.');
    }
    String field(XmlElement node, String key, String pattern) {
      final raw = node.getAttribute(key) ?? '';
      final value = key == 'Rfc'
          ? raw.replaceAll(RegExp(r'^[ \r\n\t]+|[ \r\n\t]+$'), '')
          : raw;
      if (!RegExp(pattern).hasMatch(value)) throw const FormatException();
      return value;
    }

    String rfc(String tag) => field(
      root.findElements(tag, namespaceUri: ns).single,
      'Rfc',
      r'^[A-ZÑ&]{3,4}[0-9]{6}[A-Z0-9]{3}$',
    );
    final stamps = root
        .findElements('Complemento', namespaceUri: ns)
        .expand(
          (c) => c.findElements(
            'TimbreFiscalDigital',
            namespaceUri: 'http://www.sat.gob.mx/TimbreFiscalDigital',
          ),
        );
    if (stamps.length != 1) {
      throw const LookupFailure(
        'Se necesita un único timbre fiscal digital con folio UUID.',
      );
    }
    final uuid = field(
      stamps.single,
      'UUID',
      r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
    );
    final total = field(root, 'Total', r'^[0-9]{1,18}(?:\.[0-9]{1,6})?$');
    final seal = field(root, 'Sello', r'^[a-zA-Z0-9+/]{6,}={0,2}$');
    if (seal.length < 8) throw const FormatException();
    return (
      root: root,
      invoice: Cfdi(
        rfc('Emisor'),
        rfc('Receptor'),
        total,
        uuid,
        seal.substring(seal.length - 8),
      ),
    );
  } on LookupFailure {
    rethrow;
  } catch (_) {
    throw const LookupFailure(
      'XML inválido o incompleto. Revisa los RFC, el total, el sello y el folio fiscal.',
    );
  }
}
