import 'dart:io';

import 'package:sat_certifica/shared/qr_decoder.dart';
import 'package:sat_certifica/features/cfdi/data/invoice_qr.dart';

import 'qr_fixture.dart';

import 'package:sat_certifica/features/cfdi/data/sat_lookup.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';
import 'package:sat_certifica/features/cfdi/domain/environment.dart';

// Solo ejemplos públicos. Nunca lee archivos del usuario ni contacta producción.
Future<void> main() async {
  final api = SatLookup(environment: CfdiEnvironment.sandbox);
  for (final (example, expected) in [
    (SandboxExample.current, InvoiceStatus.current),
    (SandboxExample.cancelled, InvoiceStatus.cancelled),
  ]) {
    final f = example.invoice;
    final link =
        'https://verificacfdi.facturaelectronica.sat.gob.mx/default.aspx?id=${f.uuid}&re=${f.issuer}&rr=${f.recipient}&tt=${f.total}&fe=${f.sealEnd}';
    final qr = readInvoiceLink(decodeQrImage(qrFixture(link)));
    if (invoiceDifferences(qr, f).isNotEmpty ||
        qr.total != f.total ||
        qr.uuid != f.uuid) {
      throw StateError('La lectura QR cambió el ejemplo.');
    }
    final value = await api.consult(qr);
    if (value.status != expected) {
      throw StateError('Resultado inesperado para ${example.label}');
    }
    stdout.writeln(
      'SW Sapien · ${value.status.label} · ${value.cancellable} · EFOS ${value.efos}',
    );
  }
  // Caso de datos inconsistentes del SDK de SW.
  final current = SandboxExample.current.invoice;
  try {
    await api.consult(
      Cfdi(
        current.issuer,
        current.recipient,
        '199.16',
        current.uuid,
        current.sealEnd,
      ),
    );
    throw StateError('Se esperaba el rechazo del importe incorrecto');
  } on LookupFailure catch (e) {
    if (!e.message.contains('601')) rethrow;
    stdout.writeln('SW Sapien · Rechazo 601 confirmado');
  }
}
