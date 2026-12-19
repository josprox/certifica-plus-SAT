import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/public_data/domain/download_response.dart';
import 'package:sat_certifica/features/public_data/domain/simulation.dart';
import 'package:sat_certifica/features/public_data/presentation/data_model.dart';

const ns = 'http://DescargaMasivaTerceros.sat.gob.mx';
Uint8List soap(String body, {String code = '5000'}) => utf8.encode('''
<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" xmlns="$ns">
<s:Header><respuesta CodEstatus="$code"/></s:Header>
<s:Body>$body</s:Body></s:Envelope>''');
String verify(int state, String items) =>
    '''
<VerificaSolicitudDescargaResponse>
<VerificaSolicitudDescargaResult EstadoSolicitud="$state" NumeroCFDIs="2" CodEstatus="5000" Mensaje="Aceptada">$items</VerificaSolicitudDescargaResult>
</VerificaSolicitudDescargaResponse>''';
String zip(String data) =>
    '<RespuestaDescargaMasivaTercerosSalida><Paquete>$data</Paquete></RespuestaDescargaMasivaTercerosSalida>';
void main() {
  test(
    'Control de entregas por UUID, sin alterar conciliaciones anteriores',
    () async {
      final vm = DataModel(false);
      addTearDown(vm.dispose);
      final source = DownloadDemo()..stage = DownloadStage.available;
      final one = source.buildZip(part: 0), two = source.buildZip(part: 1);
      await vm.importResponse(bytes: soap(zip(base64Encode(one))));
      final original = vm.packages.report();
      await vm.importResponse(
        bytes: soap(verify(3, '<IdsPaquetes>A,B</IdsPaquetes>')),
      );
      await vm.startBatch();
      final review = vm.batch!;
      expect(review.expected, 2);
      expect(review.report(), contains('B|Pendiente'));
      await vm.attachDelivery('A', input: ('B.zip', one));
      expect(vm.error, contains('otro identificador'));
      expect(review.count, 0);
      await vm.attachDelivery('A', input: ('A.zip', one));
      expect(review.count, 1);
      await vm.reconcileBatch();
      expect(vm.error, isNotNull);
      expect(vm.packages.report(), original);
      await vm.attachDelivery('B', input: ('B.zip', one));
      expect(vm.error, contains('repetidos'));
      expect(review.received, 1);
      await vm.attachDelivery(
        'B',
        input: ('entrega.xml', soap(zip(base64Encode(two)), code: '5004')),
      );
      expect(vm.error, isNotNull);
      expect(review.count, 1);
      await vm.attachDelivery(
        'B',
        input: ('entrega.xml', soap(zip(base64Encode(two)))),
      );
      expect(review.complete, isTrue);
      expect(review.report(), contains('B|Asociado|1'));
      vm.detachDelivery('A');
      expect(review.complete, isFalse);
      await vm.attachDelivery('A', input: ('A.zip', one));
      await vm.reconcileBatch();
      expect(vm.error, isNull);
      expect(vm.batch, isNull);
      expect(vm.packages.xml.length, 2);
      expect(vm.packages.duplicates, 1);
    },
  );
  test('Solo verifica solicitudes terminadas con recuento válido', () async {
    final vm = DataModel(false);
    addTearDown(vm.dispose);
    final body = verify(3, '<IdsPaquetes>A</IdsPaquetes>');
    for (final text in [
      verify(5, '<IdsPaquetes>A</IdsPaquetes>'),
      body.replaceFirst(
        'CodEstatus=',
        'CodigoEstadoSolicitud="5004" CodEstatus=',
      ),
      verify(3, ''),
      body.replaceFirst('NumeroCFDIs="2"', 'NumeroCFDIs="100001"'),
    ]) {
      await vm.importResponse(bytes: soap(text));
      await vm.startBatch();
      expect(vm.batch, isNull);
    }
    await vm.startBatch(sample: true);
    expect(vm.batch, isNull);
    await vm.importResponse(bytes: soap(body));
    await vm.startBatch();
    final source = DownloadDemo()..stage = DownloadStage.available;
    await vm.attachDelivery('A', input: ('A.zip', source.buildZip(part: 0)));
    expect(vm.batch!.status, contains('no coincide'));
    expect(vm.batch!.complete, isFalse);
    vm.closeBatch();
    expect(vm.packages.length, 0);
  });
  test('Simulación de entregas independientes, sin envío', () async {
    final vm = DataModel(true);
    addTearDown(vm.dispose);
    await vm.startBatch(sample: true);
    for (final id in vm.batch!.ids) {
      await vm.attachDelivery(id);
    }
    expect(vm.batch!.complete, isTrue);
    await vm.reconcileBatch();
    expect(vm.packages.length, 2);
  });
  test('Rechaza colisiones de identificadores y cuentas no decimales', () {
    for (final text in [
      verify(3, '<IdsPaquetes>A,a</IdsPaquetes>'),
      verify(3, '').replaceFirst('NumeroCFDIs="2"', 'NumeroCFDIs="0xA"'),
    ]) {
      expect(() => readDownloadResponse(soap(text)), throwsFormatException);
    }
  });
  test(
    'Rechaza mezcla de retenciones con CFDI y restaura la lista al cerrar',
    () async {
      final vm = DataModel(false);
      addTearDown(vm.dispose);
      final source = DownloadDemo()..stage = DownloadStage.available;
      await vm.importResponse(
        bytes: soap(verify(3, '<IdsPaquetes>A,B</IdsPaquetes>')),
      );
      await vm.startBatch();
      await vm.attachDelivery('A', input: ('A.zip', source.buildZip(part: 0)));
      source.withholding = true;
      await vm.attachDelivery('B', input: ('B.zip', source.buildZip(part: 1)));
      expect(vm.error, contains('mismo tipo'));
      expect(vm.batch!.received, 1);
      vm.closeBatch();
      expect(vm.receipt!.ids, ['A', 'B']);
      expect(vm.packages.length, 0);
    },
  );
  test('Seis estados independientes del texto del mensaje', () {
    for (final (i, label) in [
      'Aceptada',
      'En proceso',
      'Terminada',
      'Error',
      'Rechazada',
      'Vencida',
    ].indexed) {
      expect(
        readDownloadResponse(soap(verify(i + 1, ''))).summary,
        startsWith(label),
      );
    }
    expect(
      readDownloadResponse(
        soap(
          verify(
            3,
            '<IdsPaquetes>A,B</IdsPaquetes><IdsPaquetes>C</IdsPaquetes>',
          ),
        ),
      ).ids,
      ['A', 'B', 'C'],
    );
  });
  test('No acepta suplantación del espacio de nombres, duplicados ni XML de autenticación', () {
    for (final body in [
      verify(3, '<IdsPaquetes>A,A</IdsPaquetes>'),
      verify(0, ''),
      verify(3, '') + verify(3, ''),
      verify(3, '<IdsPaquetes xmlns="urn:otro">A</IdsPaquetes>'),
      '<AutenticaResponse>dato-privado</AutenticaResponse>',
      zip('UEsD%01'),
    ]) {
      expect(() => readDownloadResponse(soap(body)), throwsFormatException);
    }
  });
  for (final kind in [false, true]) {
    test('Producción, conciliación local atómica. Retenciones $kind', () async {
      final vm = DataModel(false);
      addTearDown(vm.dispose);
      final sample = DownloadDemo()
        ..stage = DownloadStage.available
        ..withholding = kind;
      final body = zip(base64Encode(sample.buildZip()));
      await vm.importResponse(bytes: soap(body));
      expect(vm.error, isNull);
      expect(vm.packages.xml.length, 2);
      final report = vm.packages.report();
      await vm.importResponse(bytes: soap(body, code: '5004'));
      expect(vm.receipt!.summary, contains('5004'));
      expect(vm.packages.duplicates, 0);
      await vm.importResponse(bytes: soap(zip('UEsD')));
      expect(vm.error, isNotNull);
      expect(vm.receipt, isNull);
      expect(vm.packages.report(), report);
      vm.clearPackages();
      expect(vm.packages.length, 0);
    });
  }
}
