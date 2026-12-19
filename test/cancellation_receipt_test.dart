import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sat_certifica/features/cfdi/domain/cancellation_receipt.dart';
import 'package:sat_certifica/features/cfdi/presentation/cancellation_panel.dart';

const a = '00000000-0000-4000-8000-000000000001';
const b = '00000000-0000-4000-8000-000000000002';
const c = '00000000-0000-4000-8000-000000000003';
const ns = 'http://cancelacfd.sat.gob.mx';
String item(String id, String code, {String attr = ''}) =>
    '<Folios xmlns="$ns" $attr><UUID>$id</UUID><EstatusUUID>$code</EstatusUUID></Folios>';
String receipt(String items) =>
    '<Acuse Fecha="2026-01-05T20:20:20.1234567" RfcEmisor="AAA010101AAA">$items</Acuse>';
CancellationReceipt parse(String xml) =>
    readCancellationReceipt((xml: utf8.encode(xml), draft: null));
void main() {
  test('El tipo de firma declarado nunca acredita autenticidad', () {
    final xml = receipt(item(a, '202'));
    const signature =
        '<Signature xmlns="http://www.w3.org/2000/09/xmldsig#"><SignedInfo><SignatureMethod Algorithm="http://www.w3.org/2001/04/xmldsig-more#hmac-sha512"/></SignedInfo><SignatureValue>AAAA</SignatureValue></Signature>';
    expect(parse(xml).signatureNotice, contains('Sin firma'));
    final signed = xml.replaceFirst('</Acuse>', '$signature</Acuse>');
    expect(parse(signed).report(), contains('HMAC-SHA512 declarado'));
    expect(
      () => parse(signed.replaceFirst('</Acuse>', '$signature</Acuse>')),
      throwsFormatException,
    );
    expect(() => parse(signed.replaceFirst('AAAA', '')), throwsFormatException);
  });
  test('Cruza folios de retención sin asignar significados de CFDI', () async {
    final vm = CancellationModel()..withholding = true;
    addTearDown(vm.dispose);
    await vm.generate('AAA010101AAA', '$a|02');
    await vm.loadReceipt(bytes: utf8.encode(receipt(item(a, '202'))));
    expect(vm.error, isNull);
    expect(vm.receipt!.match(a), 'En ambos');
    expect(
      vm.receipt!.report(),
      contains('Retenciones · código sin interpretar'),
    );
    expect(vm.receipt!.report(), isNot(contains('ya estaba cancelado')));
  });

  test(
    'Compara ambos conjuntos, sin inferir cancelación por recepción',
    () async {
      final vm = CancellationModel();
      addTearDown(vm.dispose);
      await vm.generate('AAA010101AAA', '$a|02\n$b|03');
      await vm.loadReceipt(
        bytes: utf8.encode(receipt(item(a, '201') + item(c, '202'))),
      );
      expect(vm.error, isNull);
      final data = vm.receipt!;
      expect(
        data.comparison,
        '1 en ambos · 1 solo en borrador · 1 solo en acuse',
      );
      expect(
        data.report(),
        contains(
          '$a|201|Solicitud recibida, sin confirmación de cancelación|En ambos',
        ),
      );
      expect(data.report(), contains('$b|||Solo en borrador'));
      expect(
        data.report(),
        contains('$c|202|El folio ya estaba cancelado|Solo en acuse'),
      );
      vm.clearReceipt();
      expect(vm.draft, isNotNull);
      expect(vm.receipt, isNull);
    },
  );
  test('Rechaza otro emisor sin perder el borrador', () async {
    final vm = CancellationModel();
    addTearDown(vm.dispose);
    await vm.generate('BBB010101AAA', '$a|02');
    await vm.loadReceipt(bytes: utf8.encode(receipt(item(a, '201'))));
    expect(vm.error, contains('mismo emisor'));
    expect(vm.receipt, isNull);
    expect(vm.draft, isNotNull);
  });
  test('Respuesta del receptor y código no catalogado', () {
    final xml =
        '<AcuseAceptacionRechazo Fecha="2026-01-05T11:00:00" RfcReceptor="AAA010101AAA">${item(a, '1001', attr: 'Respuesta="Rechazo"')}</AcuseAceptacionRechazo>';
    expect(
      parse(xml).report(),
      contains('Receptor|AAA010101AAA|$a|1001|Rechazo|Sin comparar'),
    );
    expect(
      parse(receipt(item(a, '999'))).report(),
      contains('999|Código sin interpretar'),
    );
  });
  test('Rechaza XML ambiguo, inválido o de otra operación', () {
    final valid = receipt(item(a, '201'));
    for (final xml in [
      receipt(''),
      receipt(item(a, '201') + item(a, '202')),
      valid.replaceAll(ns, 'urn:otro'),
      valid.replaceFirst('01-05', '02-31'),
      valid.replaceFirst(a, '=1'),
      valid.replaceFirst('201', '<otro/>201'),
      '< !DOCTYPE Acuse >$valid'.replaceFirst('< !', '<!'),
      '<Cancelacion/>',
    ]) {
      expect(() => parse(xml), throwsFormatException);
    }
  });
  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('Lectura y exportación visibles a $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 820);
      addTearDown(tester.view.reset);
      final vm = CancellationModel();
      addTearDown(vm.dispose);
      final data = parse(receipt(item(a, '201')));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ReceiptReview(data, vm, false)),
          ),
        ),
      );
      expect(find.textContaining('sin confirmación'), findsOneWidget);
      expect(find.text('Guardar revisión completa'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
