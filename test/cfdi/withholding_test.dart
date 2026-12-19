import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sat_certifica/features/cfdi/data/invoice_qr.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';
import 'package:sat_certifica/features/cfdi/data/withholding.dart';
import 'package:sat_certifica/features/cfdi/presentation/withholding_panel.dart';
import 'package:sat_certifica/features/public_data/domain/packages.dart';

import '../../tool/qr_fixture.dart' as f;

void main() {
  const link = f.withholdingLink, xml = f.withholdingXml;
  final old = xml
      .replaceAll('retencionpago/2', 'retencionpago/1')
      .replaceFirst('2.0', '1.0')
      .replaceFirst('RfcE', 'RFCEmisor')
      .replaceFirst('NacionalidadR="Extranjero"', 'Nacionalidad="Nacional"')
      .replaceFirst(
        'Extranjero NumRegIdTribR="TEST-34"',
        'Nacional RFCRecep="XAXX010101000"',
      )
      .replaceFirst('MontoTotOperacion', 'montoTotOperacion')
      .replaceFirst('SelloCFD', 'selloCFD');
  test('Retención nacional 1.0 y paquete local', () {
    final receipt = readWithholdingXml(utf8.encode(old));
    final qr = readWithholdingLink(
      link.replaceFirst('nr=TEST-34', 'rr=XAXX010101000'),
    );
    expect(receipt.compare(qr), isEmpty);
    expect(
      readPackage(('r.xml', utf8.encode(old))).xml.values.single.receiver,
      'XAXX010101000',
    );
  });
  test('Registro extranjero opcional y sin confundir RFC', () {
    final doc = readWithholdingXml(utf8.encode(xml));
    expect(doc.compare(readWithholdingLink(link)), isEmpty);
    expect(doc.compare(readWithholdingLink(link.split('&nr').first)), [
      'registro extranjero',
    ]);
    expect(
      readWithholdingXml(
        utf8.encode(xml.replaceFirst(' NumRegIdTribR="TEST-34"', '')),
      ).compare(readWithholdingLink(link.split('&nr').first)),
      isEmpty,
    );
    expect(() => readInvoiceLink(link), throwsA(isA<LookupFailure>()));
    for (final url in [
      f.invoiceLink,
      '$link&rr=XAXX010101000',
      '$link&nr=X',
      '$link#test',
      link.replaceFirst('gob.mx', 'gob.mx.ejemplo'),
    ]) {
      expect(() => readWithholdingLink(url), throwsFormatException);
    }
  });
  test('Sellos ausentes o distintos, receptor contradictorio y DTD', () {
    final parsed = readWithholdingLink(link);
    expect(
      readWithholdingXml(
        utf8.encode(xml.replaceFirst('Sello="ABAAAAAA=="', '')),
      ).compare(parsed),
      contains('sello incompleto'),
    );
    final mismatch = utf8.encode(
      xml.replaceFirst('SelloCFD="AB', 'SelloCFD="BB'),
    );
    expect(readWithholdingXml(mismatch).differentStamp, isTrue);
    expect(() => readPackage(('x.xml', mismatch)), throwsFormatException);
    for (final bad in [
      '<!DOCTYPE xml>$xml',
      xml.replaceFirst('Extranjero', 'Nacional'),
      xml.replaceFirst('r:Complemento', 'r:Otro'),
    ]) {
      expect(() => readWithholdingXml(utf8.encode(bad)), throwsFormatException);
    }
  });
  test(
    'Nunca abre con diferencias o en sandbox. Portal sin parámetros',
    () async {
      expect(
        withholdingPortal.toString(),
        'https://prodretencionverificacion.clouda.sat.gob.mx/',
      );
      for (final sandbox in [false, true]) {
        final vm = WithholdingModel(sandbox);
        addTearDown(vm.dispose);
        await vm.select(false, bytes: utf8.encode(xml));
        await vm.select(
          true,
          bytes: f.qrFixture(link.replaceFirst('100.00', '100.01')),
        );
        expect(vm.differences, ['monto']);
        expect(vm.canOpen, isFalse);
        await vm.open();
        expect(vm.error, isNull);
        await vm.select(true, bytes: f.qrFixture(link));
        expect(vm.differences, isEmpty);
        expect(vm.canOpen, !sandbox);
      }
    },
  );
  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('Vista de retenciones a $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 820);
      addTearDown(tester.view.reset);
      final vm = WithholdingModel(false)
        ..xml = readWithholdingXml(utf8.encode(xml))
        ..qr = readWithholdingLink(link);
      addTearDown(vm.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: WithholdingPanel(vm)),
          ),
        ),
      );
      expect(find.textContaining('Coinciden los datos'), findsOneWidget);
      expect(find.textContaining('Registro extranjero'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
