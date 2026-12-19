import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sat_certifica/features/cfdi/data/invoice_qr.dart';
import 'package:sat_certifica/features/cfdi/data/invoice_xml.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';
import 'package:sat_certifica/features/cfdi/presentation/cfdi_model.dart';
import 'package:sat_certifica/features/cfdi/presentation/cfdi_page.dart';
import 'package:sat_certifica/shared/qr_decoder.dart';

import '../../tool/qr_fixture.dart' as sample;

class Recorder implements CfdiLookup {
  int calls = 0;
  @override
  Future<Receipt> consult(Cfdi invoice) async {
    calls++;
    return const Receipt(InvoiceStatus.current);
  }
}

void main() {
  const link = sample.invoiceLink;
  final xml = readInvoice(
    File('tool/fixtures/cfdi-ficticio.xml').readAsBytesSync(),
  );
  final qr = readInvoiceLink(link);
  final other = readInvoiceLink(
    link.replaceFirst('1160.000000', '1160.000001'),
  );
  test('Lee foto JPEG y compara con el XML sin red', () {
    final result = readInvoiceLink(
      decodeQrImage(sample.qrFixture(link, jpeg: true)),
    );
    expect(invoiceDifferences(xml, result), isEmpty);
    expect(invoiceDifferences(xml, other), ['total']);
  });
  test('Conserva caracteres literales y codificados y no redondea', () {
    final raw = link
        .replaceFirst('AAA010101AAA', 'H&E951128469')
        .replaceFirst('AAAAAA==', 'Ab+/12==');
    final escaped = raw
        .replaceFirst('H&E', 'H%26E')
        .replaceFirst('Ab+/12==', 'Ab%2B%2F12%3D%3D');
    final f = readInvoiceLink(raw);
    expect(f.sealEnd, 'Ab+/12==');
    expect(f.issuer, 'H&E951128469');
    expect(readInvoiceLink(raw.replaceFirst('H&E', '%20H&E')).issuer, f.issuer);
    expect(
      () => readInvoiceLink(raw.replaceFirst('H&E', 'H%20&E')),
      throwsA(isA<LookupFailure>()),
    );
    expect(
      invoiceDifferences(
        f,
        readInvoiceLink(raw.replaceFirst('H&E', 'H&amp;E')),
      ),
      isEmpty,
    );
    expect(invoiceDifferences(f, readInvoiceLink(escaped)), isEmpty);
    final large = readInvoiceLink(
      link.replaceFirst('1160.000000', '999999999999999999.000001'),
    );
    final next = readInvoiceLink(
      link.replaceFirst('1160.000000', '999999999999999999.000002'),
    );
    expect(invoiceDifferences(large, next), ['total']);
  });
  test('Rechaza dominios, dobles parámetros, truncamientos y anexos', () {
    for (final bad in [
      link.replaceFirst('https', 'http'),
      link.replaceFirst('gob.mx', 'gob.mx.example'),
      link.replaceFirst('gob.mx', 'gob.mx@evil.example'),
      link.replaceFirst('default.aspx', 'x'),
      link.replaceFirst('tt=', 'tt=1&tt='),
      link.replaceFirst('AAAAAA==', 'AAAAA=='),
      link.replaceFirst('rr=', 'xx='),
      link.replaceFirst('tt=1160.000000', 'tt=1e4'),
      '$link&go=https://example.org',
      '$link#x',
    ]) {
      expect(() => readInvoiceLink(bad), throwsA(isA<LookupFailure>()));
    }
  });
  test(
    'Bloquea la consulta ante discrepancia y detiene el seguimiento',
    () async {
      final api = Recorder();
      Cfdi? value = other;
      final model = CfdiModel(
        lookup: api,
        pick: () async => xml,
        pickQr: () async => value,
      );
      addTearDown(model.dispose);
      await model.select();
      await model.compare();
      expect(model.invoice, same(xml));
      expect(model.conflict, isTrue);
      await model.consult();
      value = null;
      await model.compare();
      await model.consult();
      expect(api.calls, 0);
      value = qr;
      await model.compare();
      expect(model.conflict, isFalse);
      expect(api.calls, 0);
      await model.consult();
      expect(api.calls, 1);
      model.watch(true);
      value = other;
      await model.compare();
      expect(model.watching, isFalse);
      expect(model.receipt, isNull);
      expect(model.checkedAt, isNull);
      model.clear();
      expect(model.differences, isNull);
    },
  );
  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('QR a XML conserva la confirmación a $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 820);
      addTearDown(tester.view.reset);
      final api = Recorder();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CfdiPage(
              createModel: () => CfdiModel(
                lookup: api,
                pick: () async => xml,
                pickQr: () async => qr,
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        final f = find.text(label);
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap('Leer QR de factura');
      await tap('Comparar con XML');
      expect(find.textContaining('Coinciden los cinco'), findsOneWidget);
      await tap('Consultar al SAT');
      await tap('Volver');
      expect(api.calls, 0);
      await tap('Quitar');
      expect(find.text('Leer QR de factura'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
