// Uso manual con autorización. No se ejecuta en las pruebas automáticas.
import 'dart:io';

import 'package:sat_certifica/features/cfdi/data/invoice_xml.dart';
import 'package:sat_certifica/features/cfdi/data/sat_lookup.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';

Future<Cfdi> load(String path) async {
  final file = File(path);
  if (!path.toLowerCase().endsWith('.xml') ||
      !await file.exists() ||
      await file.length() > maxInvoiceBytes) {
    throw const LookupFailure('Se requieren dos XML locales de hasta 5 MB.');
  }
  return readInvoice(await file.readAsBytes());
}

Future<void> main(List<String> args) async {
  if (args.length != 3 || args.first != '--autorizar-consulta-sat') {
    stderr.writeln(
      'Uso con autorización explícita para enviar ambos RFC, total, UUID y sufijo del sello al SAT\ndart tool/compare_cfdi.dart --autorizar-consulta-sat vigente.xml cancelado.xml',
    );
    exitCode = 64;
    return;
  }
  try {
    final current = await load(args[1]);
    final cancelled = await load(args[2]);
    if (current.uuid.toUpperCase() == cancelled.uuid.toUpperCase()) {
      throw const LookupFailure(
        'Se requieren dos folios distintos. No se realizó ninguna consulta.',
      );
    }
    final api = SatLookup();
    for (final (invoice, expected) in [
      (current, InvoiceStatus.current),
      (cancelled, InvoiceStatus.cancelled),
    ]) {
      try {
        final receipt = await api.consult(invoice);
        final matches = receipt.status == expected;
        stdout.writeln(
          'Esperado ${expected.label} · SAT ${receipt.status.label} · ${matches ? "Coincide" : "Revisar"}',
        );
        if (!matches) exitCode = 1;
      } on LookupFailure catch (e) {
        stderr.writeln(e.message);
        exitCode = 1;
      }
    }
  } on LookupFailure catch (e) {
    stderr.writeln(e.message);
    exitCode = 1;
  } catch (_) {
    stderr.writeln('No fue posible completar la comparación.');
    exitCode = 1;
  }
}
