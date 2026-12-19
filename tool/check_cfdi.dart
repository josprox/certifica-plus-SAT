// Prueba explícita de conectividad. Solo usa datos ficticios fijos.
import 'dart:io';

import 'package:sat_certifica/features/cfdi/data/invoice_xml.dart';
import 'package:sat_certifica/features/cfdi/data/sat_lookup.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';

Future<void> main() async {
  final file = File.fromUri(
    Platform.script.resolve('fixtures/cfdi-ficticio.xml'),
  );
  final invoice = readInvoice(await file.readAsBytes());
  if (invoice.issuer != 'AAA010101AAA' ||
      invoice.recipient != 'XAXX010101000' ||
      invoice.total != '1160.00' ||
      invoice.uuid != '11111111-1111-4111-8111-111111111111' ||
      invoice.sealEnd != 'AAAAAA==') {
    throw StateError('Los datos ficticios cambiaron. Consulta cancelada.');
  }
  final receipt = await SatLookup().consult(invoice);
  if (receipt.status != InvoiceStatus.missing) {
    throw StateError('Se esperaba el código 602.');
  }
  stdout.writeln(
    'El servicio del SAT respondió 602 para el comprobante ficticio.',
  );
}
