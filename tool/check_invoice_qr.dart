import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

import 'package:sat_certifica/features/cfdi/data/invoice_qr.dart';
import 'package:sat_certifica/features/cfdi/data/invoice_xml.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';
import 'package:sat_certifica/shared/qr_decoder.dart';

import 'qr_fixture.dart';

void main() {
  // The index is produced from the local reference suites by sat_rules.py.
  final cases = jsonDecode(File('build/stamps.json').readAsStringSync()) as Map;
  var used = 0, skipped = 0;
  for (final name in cases.keys) {
    final Cfdi doc;
    try {
      doc = readInvoice(File('../$name').readAsBytesSync());
    } on LookupFailure {
      if (XmlDocument.parse(File('../$name').readAsStringSync())
              .rootElement
              .name
              .local !=
          'Retenciones') {
        rethrow;
      }
      skipped++;
      continue;
    }
    final link =
        'https://verificacfdi.facturaelectronica.sat.gob.mx/default.aspx?id=${doc.uuid}&re=${doc.issuer}&rr=${doc.recipient}&tt=${doc.total}&fe=${doc.sealEnd}';
    final image = qrFixture(link, jpeg: used.isOdd);
    final parsed = readInvoiceLink(decodeQrImage(image));
    if (invoiceDifferences(doc, parsed).isNotEmpty ||
        doc.total != parsed.total ||
        doc.uuid != parsed.uuid) {
      throw StateError('La lectura cambió datos del XML de referencia');
    }
    used++;
  }
  if (used == 0) {
    throw StateError('Faltan muestras de CFDI con timbre y sello');
  }
  stdout.writeln(
    'XML → QR → datos · $used coincidencias, $skipped retenciones fuera del servicio de CFDI. Sin red.',
  );
}
