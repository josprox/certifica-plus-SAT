import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/public_data/domain/diot_xml.dart';
import 'package:sat_certifica/features/public_data/domain/batch.dart';

String doc(int id, {bool rep = false}) =>
    '''<c:Comprobante xmlns:c="http://www.sat.gob.mx/cfd/4" Version="4.0" Fecha="2025-02-01T10:00:00" TipoDeComprobante="${rep ? 'P' : 'I'}" Sello="AAAAAAAA" Total="100" Moneda="MXN" MetodoPago="PUE">
<c:Emisor Rfc="AAA010101AAA"/><c:Receptor Rfc="BBB010101BBB"/>
${rep ? '' : '<c:Impuestos><c:Traslados><c:Traslado Impuesto="002" TipoFactor="Tasa" TasaOCuota="0.160000" Base="100.500001"/><c:Traslado Impuesto="002" TipoFactor="Exento" Base="4.50"/></c:Traslados></c:Impuestos>'}
<c:Complemento>
${rep ? '<p:Pagos xmlns:p="http://www.sat.gob.mx/Pagos20" Version="2.0"><p:Totales TotalTrasladosBaseIVA16="100.00" TotalTrasladosBaseIVA0="80" TotalRetencionesIVA="8"/><p:Pago FechaPago="2025-02-02T12:00:00"/></p:Pagos>' : ''}
<t:TimbreFiscalDigital xmlns:t="http://www.sat.gob.mx/TimbreFiscalDigital" UUID="11111111-2222-3333-4444-55555555555$id"/></c:Complemento></c:Comprobante>''';
DiotSummary summarize(List<String> docs) {
  final zip = Archive();
  for (final (i, xml) in docs.indexed) {
    zip.addFile(ArchiveFile.bytes('$i.xml', utf8.encode(xml)));
  }
  return summarizeDiot((
    'test.zip',
    Uint8List.fromList(ZipEncoder().encode(zip)),
  ));
}

void main() {
  test('DIOT suma antes de ajustar y baja los 50 centavos exactos', () {
    String value(List<String> values) => summarize([
      for (final (i, v) in values.indexed) doc(i).replaceFirst('100.500001', v),
    ]).rows.split('|')[11];
    expect(value(['101.50']), '101');
    expect(value(['101.51']), '102');
    expect(value(['101.49']), '101');
    expect(value(['50.75', '50.75']), '101');
  });
  test('Suma por proveedor, excluye PPD y requiere decisiones del usuario', () {
    final s = summarize([
      doc(1),
      doc(2, rep: true),
      doc(3).replaceFirst('PUE', 'PPD'),
    ]);
    expect([s.pue, s.rep, s.ppd], [1, 1, 1]);
    final row = s.rows.split('|');
    expect(row.length, 54);
    expect([row[11], row[47], row[49], row[50]], ['201', '8', '4', '80']);
    expect(row[21], isEmpty);
    expect(() => prepareBatch(s.rows, diot: true), throwsFormatException);
    row[1] = '02';
    row[53] = '01';
    expect(prepareBatch(row.join('|'), diot: true), row.join('|'));
  });
  test(
    'Rechaza duplicados, moneda no admitida, mezcla de meses o receptores',
    () {
      for (final other in [
        doc(1),
        doc(2).replaceFirst('MXN', 'USD'),
        doc(2).replaceFirst('2025-02', '2025-03'),
        doc(2).replaceFirst('BBB010101BBB', 'CCC010101CCC'),
        doc(2).replaceFirst('0.160000', '0.080000'),
      ]) {
        expect(() => summarize([doc(1), other]), throwsFormatException);
      }
    },
  );
}
