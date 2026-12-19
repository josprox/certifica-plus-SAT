import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/audit/domain/chain.dart';

void main() {
  final rules = File('assets/sat/chains.json').readAsStringSync();
  final example = File('assets/sandbox/chain.xml').readAsStringSync();
  AuditResult read(String xml) => auditXml((utf8.encode(xml), rules, null));
  const stamp =
      '<t:TimbreFiscalDigital xmlns:t="http://www.sat.gob.mx/TimbreFiscalDigital" Version="1.1" UUID="demo" FechaTimbrado="hoy" RfcProvCertif="AAA" SelloCFD="abc" NoCertificadoSAT="000" SelloSAT="xyz"/>';
  test('Cadena CFDI y espacios XML', () {
    final r = read(example);
    expect(
      r.original,
      '||4.0|2025-04-01T10:00:00|00000000000000000000|100.00|MXN|100.00|I|01|01000|AAA010101AAA|EJEMPLO LOCAL|601|XAXX010101000|PUBLICO EN GENERAL|01000|616|S01|01010101|1|E48|Prueba local|100.00|100.00|01||',
    );
    expect(r.seal, 'Falta el sello');
    expect(r.stamp, isNull);
  });
  test('Timbre independiente y vinculación con comprobante', () {
    expect(read(stamp).original, '||1.1|demo|hoy|AAA|abc|000||');
    final r = read(
      example.replaceFirst(
        '</c:Comprobante>',
        '<c:Complemento>$stamp</c:Complemento></c:Comprobante>',
      ),
    );
    expect(r.stamp, read(stamp).original);
    expect(r.original, read(example).original);
    expect(r.stampSeal, contains('no coincide'));
  });
  test('Rechaza DTD, versión incorrecta y complemento desconocido', () {
    for (final xml in [
      '<!DOCTYPE x>$example',
      example.replaceFirst('4.0', '3.2'),
      example.replaceFirst(
        '</c:Comprobante>',
        '<c:Complemento><otro/></c:Complemento></c:Comprobante>',
      ),
    ]) {
      expect(() => read(xml), throwsFormatException);
    }
  });
}
