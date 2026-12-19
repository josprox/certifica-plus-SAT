import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/audit/domain/draft.dart';
import 'package:sat_certifica/features/audit/domain/guided_invoice.dart';
import 'package:sat_certifica/features/audit/domain/chain.dart';

void main() {
  PreparedInvoice sample(List<InvoiceLine> items) => guidedInvoice(
    issuer: (
      rfc: 'AAA010101AAA',
      name: 'DEMO LOCAL',
      postal: '01000',
      regime: '601',
    ),
    recipient: (
      rfc: 'BBB010101BB1',
      name: 'OTRA DEMO',
      postal: '01000',
      regime: '601',
    ),
    method: 'PPD',
    payment: '',
    usage: 'G03',
    items: items,
    date: DateTime(2025, 2, 1),
  );
  InvoiceLine line(String price, Vat? vat) =>
      InvoiceLine('01010101', 'E48', 'Prueba', '1', price, vat);
  test('Suma y redondea por tasa, separa exento y no objeto y pasa el esquema local', () {
    final result = sample([
      line('0.03', Vat.standard),
      line('0.03', Vat.standard),
      line('15.55', Vat.zero),
      line('10.01', Vat.exempt),
      line('1', Vat.outside),
    ]);
    expect(result.subtotal, '26.62');
    expect(result.taxes, '0.01');
    expect(result.total, '26.63');
    final xml = buildDraft((
      result.json,
      File('assets/sat/schema.gz').readAsBytesSync(),
      '',
      false,
    ));
    final root = readFiscalXml(utf8.encode(xml));
    expect(root.getAttribute('FormaPago'), '99');
    expect(root.getAttribute('Sello'), isNull);
    expect(root.getAttribute('Total'), '26.63');
  });
  InvoiceLine custom(
    String qty,
    String price,
    String discount, [
    Vat vat = Vat.standard,
  ]) => InvoiceLine(
    '01010101',
    'E48',
    'Prueba',
    qty,
    price,
    vat,
    discount: discount,
  );

  InvoiceLine retained(
    Vat vat,
    Set<Withholding> selected, {
    String price = '15390.30',
    String discount = '',
  }) => InvoiceLine(
    '10101702',
    'E48',
    'Servicio',
    '1',
    price,
    vat,
    discount: discount,
    withhold: selected,
  );
  test('Retenciones con y sin traslado y sellado de prueba', () {
    final result = sample([
      retained(Vat.standard, {Withholding.iva, Withholding.isr}),
    ]);
    expect(result.total, '14672.08');
    expect(result.retained, '3180.67');
    expect(sample([retained(Vat.onlyIsr, {})]).total, '13851.27');
    expect(
      sample([
        retained(Vat.exempt, {Withholding.isr}),
      ]).total,
      '13851.27',
    );
    final schema = File('assets/sat/schema.gz').readAsBytesSync();
    final rules = File('assets/sat/chains.json').readAsStringSync();
    for (final sandbox in [false, true]) {
      final xml = buildDraft((result.json, schema, rules, sandbox));
      final root = readFiscalXml(utf8.encode(xml));
      expect(root.getAttribute('Sello') != null, sandbox);
      expect(
        root.descendants.whereType<XmlElement>().where(
          (e) => e.name.local == 'Retencion',
        ),
        hasLength(4),
      );
    }
  });
  test('Suma por impuesto antes de redondear a centavos y resta descuento', () {
    final result = sample([
      for (int i = 0; i < 2; i++)
        retained(
          Vat.standard,
          {Withholding.isr, Withholding.iva},
          price: '1.05',
          discount: '1',
        ),
    ]);
    expect(result.retained, '0.02');
    expect(result.total, '0.10');
  });
  test(
    'Bloquea retenciones incompatibles y acumulados menores a un centavo',
    () {
      for (final item in [
        retained(Vat.outside, {Withholding.isr}),
        retained(Vat.exempt, {Withholding.iva}),
        retained(Vat.zero, {Withholding.iva}),
        retained(Vat.onlyIsr, {Withholding.iva}),
        retained(Vat.standard, {Withholding.isr}, price: '0.01'),
      ]) {
        expect(() => sample([item]), throwsFormatException);
      }
    },
  );
  test('Descuento antes del IVA y cantidades decimales en ambos ambientes', () {
    final result = sample([
      custom('1.25', '100.123456', '5.15'),
      custom('2', '10', '1', Vat.exempt),
      custom('1', '15', '2', Vat.outside),
    ]);
    expect(result.subtotal, '160.15');
    expect(result.discount, '8.15');
    expect(result.taxes, '19.20');
    expect(result.total, '171.20');
    final schema = File('assets/sat/schema.gz').readAsBytesSync();
    final rules = File('assets/sat/chains.json').readAsStringSync();
    for (final sandbox in [false, true]) {
      final xml = buildDraft((result.json, schema, rules, sandbox));
      final root = readFiscalXml(utf8.encode(xml));
      expect(root.getAttribute('Descuento'), '8.15');
      expect(root.getAttribute('Sello') != null, sandbox);
      final concept = root.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'Concepto')
          .first;
      expect(concept.getAttribute('Importe'), '125.15432');
      expect(concept.getAttribute('ValorUnitario'), '100.123456');
      expect(concept.getAttribute('Descuento'), '5.15');
      final transfer = concept.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'Traslado')
          .single;
      expect(transfer.getAttribute('Base'), '120.00432');
      expect(transfer.getAttribute('Importe'), '19.200691');
    }
  });
  test(
    'Acumula las fracciones antes de redondear y omite descuentos en cero',
    () {
      final r = sample([
        custom('1', '0.004', ''),
        custom('1', '0.004', '0.00'),
      ]);
      expect(r.subtotal, '0.01');
      expect(r.json, isNot(contains('Descuento')));
      expect(sample([custom('0.000001', '5000.00', '')]).subtotal, '0.01');
      expect(
        sample([custom('1', '900719925474', '0.01')]).total,
        '1044835113549.83',
      );
    },
  );
  test(
    'No admite precios con separador ambiguo, base nula ni descuento excesivo',
    () {
      for (final item in [
        custom('1.0000001', '2', ''),
        custom('0', '2', ''),
        custom('1', '2,10', ''),
        custom('1', '2', '2.01'),
        custom('1', '2', '2'),
        custom('1', '2', '-1'),
        custom('1', '2', '0.001'),
        custom('999999999', '999999999999', ''),
      ]) {
        expect(() => sample([item]), throwsFormatException);
      }
    },
  );
  test('Rechaza importes negativos, totales menores a un centavo y tratamientos sin elegir', () {
    for (final item in [
      line('1', null),
      line('-1', Vat.zero),
      line('0.001', Vat.standard),
    ]) {
      expect(() => sample([item]), throwsFormatException);
    }
  });
}
