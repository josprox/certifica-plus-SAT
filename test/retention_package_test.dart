import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/public_data/domain/packages.dart';
import 'package:sat_certifica/features/public_data/domain/worksheets.dart';
import 'package:sat_certifica/features/certifica/application/bundle.dart';

import '../tool/qr_fixture.dart' as f;

const uuid = '11111111-1111-4111-8111-111111111111';
const header =
    'Uuid~RfcEmisor~NombreEmisor~RfcReceptor~NombreReceptor~RfcPac~FechaEmision~FechaCertificacionSat~MontoOp~MontoRet~Estatus~FechaCancelacion';
String txt({String receiver = 'XAXX010101000', String held = '8.30'}) =>
    '$header\r\n$uuid~AAA010101AAA~Empresa~$receiver~Persona~AAA010101AAA~2026-01-02~2026-01-02~100.0000~$held~1~';
String xml({bool old = false, bool foreign = false}) {
  var s = f.withholdingXml
      .replaceFirst('Version=', 'CveRetenc="01" Version=')
      .replaceFirst(
        '<r:Totales',
        '<r:Periodo MesIni="1" MesFin="12" Ejercicio="2025"/><r:Totales MontoTotGrav="80.000001" MontoTotExent="19.999999" MontoTotRet="8.300000"',
      );
  if (!foreign) {
    s = s
        .replaceFirst('NacionalidadR="Extranjero"', 'NacionalidadR="Nacional"')
        .replaceFirst(
          'Extranjero NumRegIdTribR="TEST-34"',
          'Nacional RfcR="XAXX010101000"',
        );
  }
  if (old) {
    s = s
        .replaceFirst('retencionpago/2', 'retencionpago/1')
        .replaceFirst('2.0', '1.0')
        .replaceFirst('RfcE', 'RFCEmisor')
        .replaceFirst('NacionalidadR', 'Nacionalidad')
        .replaceFirst('RfcR', 'RFCRecep')
        .replaceFirst('Ejercicio', 'Ejerc')
        .replaceAll('MontoTot', 'montoTot')
        .replaceFirst('SelloCFD', 'selloCFD');
  }
  return s;
}

PackageIndex pair(String doc, String meta) => readPackage((
  'test.zip',
  bundle({'r.xml': utf8.encode(doc), 'r.txt': utf8.encode(meta)}),
));

void main() {
  for (final old in [true, false]) {
    test(
      'Conciliación de retenciones ${old ? 1 : 2}.0 por periodo y con seis decimales',
      () {
        final index = pair(xml(old: old), txt());
        expect(index.outcome(uuid), 'Coincide');
        expect(
          worksheet(index),
          contains(
            '2025-01 a 2025-12|AAA010101AAA|XAXX010101000|01|Vigente|1|100.000000|80.000001|19.999999|8.300000',
          ),
        );
        expect(worksheet(index), isNot(contains('2026')));
        expect(index.report(), contains('Coincide|8.300000'));
        final mixed = pair(xml(old: old), txt(held: '8.300001'));
        expect(mixed.outcome(uuid), 'Revisar datos');
        expect(mixed.report().split('\r\n')[1], isNot(contains('Cancelado')));
        expect(mixed.differences(uuid), 'Monto retenido');
        expect(worksheet(mixed), isNot(contains('8.300000')));
        index.merge(mixed);
        expect(index.outcome(uuid), 'Duplicado con diferencias');
      },
    );
  }
  test('No asigna estado de factura a retención ni acepta encabezados ambiguos', () {
    final invoice =
        'Uuid~RfcEmisor~RfcReceptor~Monto~Estatus\n$uuid~AAA010101AAA~XAXX010101000~100~0';
    final mixed = pair(xml(), invoice);
    expect(mixed.differences(uuid), 'Tipo de comprobante');
    expect(mixed.outcome(uuid), 'Revisar datos');
    expect(mixed.report().split('\r\n')[1], isNot(contains('Cancelado')));
    expect(worksheet(mixed), isNot(contains('Cancelado')));
    for (final bad in [
      txt().replaceFirst('MontoOp', 'Monto'),
      txt().replaceFirst('MontoRet', 'MontoOp'),
      txt(held: '1.1234567'),
      txt(held: '-3'),
      txt(held: ''),
    ]) {
      expect(() => pair(xml(), bad), throwsFormatException);
    }
  });
  test('No confirma receptor extranjero vacío ni expone su identificador', () {
    final doc = xml(foreign: true);
    final data = pair(doc, txt(receiver: ''));
    expect(data.outcome(uuid), 'Sin RFC para comparar');
    expect(data.report(), isNot(contains('TEST-34')));
    data.merge(
      readPackage((
        'r.xml',
        utf8.encode(doc.replaceFirst('TEST-34', 'TEST-35')),
      )),
    );
    expect(data.conflicts, contains(uuid));
  });
  test(
    'Excluye periodos invertidos y montos ausentes sin rellenar con cero',
    () {
      for (final bad in [
        xml().replaceFirst('MesIni="1"', 'MesIni="13"'),
        xml().replaceFirst('MontoTotRet', 'x'),
        xml().replaceFirst('MontoTotGrav', 'x'),
      ]) {
        final data = pair(bad, txt());
        expect(worksheet(data), contains('UUID excluido'));
        expect(worksheet(data), isNot(contains('8.300000')));
      }
    },
  );
}
