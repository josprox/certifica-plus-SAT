import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sat_certifica/features/trade/domain/vucem.dart';
import 'package:sat_certifica/features/trade/data/contract_client.dart';
import 'package:sat_certifica/features/trade/presentation/trade_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'WSDL de referencia, respuesta, error y separación de ambiente',
    () async {
      final vm = TradeModel(true);
      for (final service in TradeService.values) {
        vm.choose(service);
        expect(vm.contract, isNull);
        await vm.load(online: true);
        expect(vm.error, isNotNull);
        await vm.read(demo: true, fault: true);
        expect(vm.report?.fault, isTrue);

        await vm.load();
        expect(vm.error, isNull);
        expect(vm.contract!.alternateAddress, isTrue);
        expect(
          vm.contract!.operations.length,
          {TradeService.value, TradeService.acknowledgments}.contains(service)
              ? 2
              : 1,
        );
        await vm.read(demo: true);
        expect(vm.report?.fault, isFalse, reason: '$service · ${vm.error}');
        expect(vm.report!.fields, isNotEmpty);
        if (service == TradeService.value) {
          expect(vm.report!.fields.single, contains('Número de operación'));
          await vm.read(demo: true, updateDemo: true);
          expect(vm.report!.fields.single, contains('Ejemplo local'));
        }
        if (service == TradeService.item ||
            service == TradeService.declaration) {
          expect(vm.report!.label, contains('2013'));
        }
      }
      vm.dispose();
    },
  );
  test('Acuses de VUCEM distinguen error, vacío y documento sin inferir operación', () {
    final c = parseContract((
      TradeService.acknowledgments,
      File('assets/sat/acknowledgments.wsdl').readAsBytesSync(),
    ));
    expect(
      c.operations.map((e) => e.name),
      unorderedEquals(['consultarAcuseEdocument', 'consultarAcuseCove']),
    );
    TradeReport parse(String body, {String attrs = ''}) => readReply((
      c,
      utf8.encode(
        '<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><s:Body><r:responseConsultaAcuses xmlns:r="${c.service.namespace}" $attrs>$body</r:responseConsultaAcuses></s:Body></s:Envelope>',
      ),
    ));
    const start = '<code>0</code><error>false</error>';
    final ok = parse(
      '$start<mensaje><claveMensaje>01</claveMensaje><descripcion>Listo</descripcion></mensaje><acuseDocumento>privado</acuseDocumento>',
    );
    expect(ok.label, contains('documento incluido'));
    expect(ok.label, isNot(contains('consultarAcuseEdocument')));
    expect(ok.fields.join(), isNot(contains('privado')));
    expect(ok.fields.join(), contains('Listo'));
    expect(ok.fault, isFalse);
    expect(parse(start).label, contains('sin documento'));
    expect(parse('', attrs: 'xsi:nil="true"').fault, isTrue);
    expect(parse('<code>-1</code><error>1</error>').fault, isTrue);
    expect(
      parse(
        '$start<mensajeErrores><descripcion>Rechazado</descripcion></mensajeErrores>',
      ).fault,
      isTrue,
    );
    expect(parse('$start<mensajeErrores xsi:nil="true"/>').fault, isFalse);
    for (final data in [
      '',
      '<code>1</code>',
      '<code>2147483648</code><error>0</error>',
      '<error>0</error><code>1</code>',
      '<code>1</code><error>no</error>',
      '$start<error>true</error>',
      '$start<mensaje><token>test</token></mensaje>',
      '$start<r:acuseDocumento/>',
    ]) {
      expect(() => parse(data), throwsFormatException);
    }
  });
  test('E-Document separa monedas y versiones sin exponer datos personales', () {
    final c = parseContract((
      TradeService.document,
      File('assets/sat/document.wsdl').readAsBytesSync(),
    ));
    final root = File('assets/sat/cove-demo.xml').readAsStringSync();
    TradeReport read(String body) => readReply((
      c,
      utf8.encode(
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>$body</s:Body></s:Envelope>',
      ),
    ));
    final item = RegExp('<mercancia>.*?</mercancia>').firstMatch(root)![0]!;
    final text = root
        .replaceFirst(
          item,
          item +
              item.replaceFirst('20.10', '9007199254740993.007') +
              item.replaceFirst('MXN', 'USD'),
        )
        .replaceAll('<calle>', '<calle>PRIVATE')
        .replaceAll('<identificacion>', '<identificacion>SECRET');
    final report = read(text);
    expect(report.fields, contains('COVE · MXN · 9007199254741013.107'));
    expect(report.fields, contains('COVE · USD · 20.10'));
    expect(report.fields, contains('Adenda 1 · MXN · 20.10'));
    expect(report.fields.join(), isNot(contains('PRIVATE')));
    expect(report.fields.join(), isNot(contains('SECRET')));
    final error = read(
      root.replaceFirst(
        '<errores/>',
        '<errores><error>Rechazo</error></errores>',
      ),
    );
    expect(error.fault, isTrue);
    expect(error.fields.join(), isNot(contains('MXN')));
    expect(read(root.replaceFirst('false', '1')).fault, isTrue);
    for (final bad in [
      root.replaceFirst('false', 'no'),
      root.replaceFirst('2025-02-01', '2025-02-29'),
      root.replaceFirst('20.10', '1e3'),
      root.replaceFirst(item, ''),
      root.replaceFirst('<mensaje>', '<mensaje xmlns="">'),
      root.replaceFirst('<errores/>', '<errores/><errores/>'),
      root.replaceFirst('<factura>', '<factura><token/>'),
      root.replaceFirst('<subdivision>0', '<subdivision>2147483648'),
    ]) {
      expect(() => read(bad), throwsFormatException);
    }
  });
  test('Pedimento y partida validan espacios de nombres, datos y errores', () {
    for (final service in [TradeService.declaration, TradeService.item]) {
      final c = parseContract((
        service,
        File('assets/sat/${service.name}.wsdl').readAsBytesSync(),
      ));
      final root = File('assets/sat/${service.name}-demo.xml')
          .readAsStringSync();
      TradeReport read(String body) => readReply((
        c,
        utf8.encode(
          '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>$body</s:Body></s:Envelope>',
        ),
      ));
      final result = read(
        root
            .replaceAll('ns0:', 'other:')
            .replaceAll('xmlns:ns0', 'xmlns:other'),
      );
      expect(result.fields, contains('Valor en dólares · 1'));
      expect(result.fields.join(), isNot(contains('XXXXX')));
      expect(read(root.replaceFirst('false', 'true')).fault, isTrue);
      expect(
        () => read(root.replaceFirst('/common/ws/oxml/respuesta', '/otro')),
        throwsFormatException,
      );
      if (service == TradeService.declaration) {
        expect(
          () => read(
            root.replaceFirst('<r:pedimento>1', '<r:pedimento>10000000'),
          ),
          throwsFormatException,
        );
        expect(
          read(
            root.replaceFirst(
              '<r:numeroOperacion>1',
              '<r:numeroOperacion>9223372036854775807',
            ),
          ).fields.first,
          contains('9223372036854775807'),
        );
      }
    }
  });
  test('Manifestación con errores o sin resultado no confirma un registro', () {
    final c = parseContract((
      TradeService.value,
      File('assets/sat/value.wsdl').readAsBytesSync(),
    ));
    TradeReport read(String body) => readReply((
      c,
      utf8.encode(
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><r:registroManifestacionResponse xmlns:r="${c.service.namespace}">$body</r:registroManifestacionResponse></s:Body></s:Envelope>',
      ),
    ));
    expect(read('').fault, isTrue);
    const message =
        '<mensaje><codigoError>001</codigoError><descripcionError>Revisar</descripcionError></mensaje>';
    expect(
      read('<return>$message<numeroOperacion>1</numeroOperacion></return>')
          .fault,
      isTrue,
    );
    expect(
      () => read(
        '<return><numeroOperacion>9223372036854775808</numeroOperacion></return>',
      ),
      throwsFormatException,
    );
    expect(() => read('<return/>'), throwsFormatException);
  });
  test('Cliente usa contratos fijos y descarta redirecciones', () async {
    for (final s in TradeService.values) {
      final client = ContractClient(
        factory: () => MockClient((request) async {
          expect(request.url.port, 443);
          expect(request.url.query, 'wsdl');
          expect(request.body, isEmpty);
          expect(request.followRedirects, isFalse);
          expect(request.method, 'GET');
          return http.Response(
            '',
            302,
            headers: {'location': 'https://example.org'},
          );
        }),
      );
      await expectLater(client.fetch(s), throwsFormatException);
    }
  });
  test('Rechaza contrato ajeno, SOAP duplicado, DTD y respuestas que no corresponden', () {
    final bytes = File('assets/sat/document.wsdl').readAsBytesSync();
    expect(
      () => parseContract((TradeService.item, bytes)),
      throwsFormatException,
    );
    final c = parseContract((TradeService.document, bytes));
    const start =
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>';
    const end = '</s:Body></s:Envelope>';
    for (final xml in [
      '<!DOCTYPE x><x/>',
      '<x/>',
      '$start<x/><x/>$end',
      '$start<ConsultarEdocumentResponse/>$end',
    ]) {
      expect(() => readReply((c, utf8.encode(xml))), throwsFormatException);
    }
    final op = c.operations.single;
    final xml =
        '$start<r:${op.output} xmlns:r="${op.namespace}"><numero>123</numero><Password>ignorar</Password></r:${op.output}>$end';
    expect(() => readReply((c, utf8.encode(xml))), throwsFormatException);
  });
}
