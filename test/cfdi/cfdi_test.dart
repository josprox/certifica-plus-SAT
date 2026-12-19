import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sat_certifica/features/cfdi/data/invoice_xml.dart';
import 'package:sat_certifica/features/cfdi/data/sat_lookup.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';
import 'package:sat_certifica/features/cfdi/presentation/cfdi_model.dart';
import 'package:sat_certifica/features/cfdi/presentation/cfdi_page.dart';
import 'package:sat_certifica/app/app.dart';

const uuid = '11111111-1111-4111-8111-111111111111';
const xml =
    '''<c:Comprobante xmlns:c="http://www.sat.gob.mx/cfd/4" Version="4.0" Total="1160.000000" Sello="ZZZZAAAAAA==">
<c:Emisor Rfc="A&amp;A010101AAA" Nombre="Dato privado"/><c:Receptor Rfc="XAXX010101000"/>
<c:Complemento><t:TimbreFiscalDigital xmlns:t="http://www.sat.gob.mx/TimbreFiscalDigital" UUID="$uuid"/></c:Complemento></c:Comprobante>''';
Cfdi parse(String text) => readInvoice(utf8.encode(text));
String answer([
  String code = 'S - Comprobante obtenido satisfactoriamente.',
  String status = 'Vigente',
]) =>
    '''<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><ConsultaResponse xmlns="http://tempuri.org/"><ConsultaResult xmlns:a="http://schemas.datacontract.org/2004/07/Sat.Cfdi.Negocio.ConsultaCfdi.Servicio"><a:CodigoEstatus>$code</a:CodigoEstatus><a:Estado>$status</a:Estado><a:EsCancelable>No cancelable</a:EsCancelable><a:EstatusCancelacion/><a:ValidacionEFOS>200</a:ValidacionEFOS></ConsultaResult></ConsultaResponse></s:Body></s:Envelope>''';
final fails = throwsA(isA<LookupFailure>());
void main() {
  test('CFDI 3.3 y 4.0 conservan decimales, RFC y sufijo', () {
    for (final source in [
      xml,
      xml.replaceFirst('4.0', '3.3').replaceFirst('cfd/4', 'cfd/3'),
    ]) {
      final data = parse(source);
      expect(data.issuer, 'A&A010101AAA');
      expect(data.total, '1160.000000');
      expect(data.sealEnd, 'AAAAAA==');
      expect(data.uuid, uuid);
    }
  });
  test('Rechaza XML incompletos, documentos con DTD y datos ambiguos', () {
    for (final source in [
      '',
      '<x>',
      '<!DOCTYPE c>$xml',
      xml.replaceFirst(uuid, ''),
      xml.replaceFirst('1160.000000', '1e5'),
      xml.replaceFirst('XAXX', 'XX'),
      xml.replaceFirst('cfd/4', 'cfd/1'),
      xml.replaceFirst('TimbreFiscalDigital', 'Otro'),
      xml.replaceFirst('ZZZZAAAAAA==', '123'),
      xml.replaceFirst('<c:Emisor', '<c:Emisor/><c:Emisor'),
    ]) {
      expect(() => parse(source), fails, reason: source);
    }
  });
  test('Solo se transmite la expresión SOAP al SAT', () async {
    final api = SatLookup(
      clientFactory: () => MockClient((r) async {
        expect(r.method, 'POST');
        expect(
          r.url.toString(),
          'https://consultaqr.facturaelectronica.sat.gob.mx/ConsultaCFDIService.svc',
        );
        expect(r.followRedirects, isFalse);
        expect(
          r.headers['SOAPAction'],
          '"http://tempuri.org/IConsultaCFDIService/Consulta"',
        );
        expect(
          r.body,
          contains(
            '?re=A&amp;A010101AAA&amp;rr=XAXX010101000&amp;tt=1160.000000&amp;id=$uuid&amp;fe=AAAAAA==',
          ),
        );
        expect(r.body, isNot(contains('Dato privado')));
        expect(r.body, isNot(contains('ZZZZ')));
        return http.Response(answer(), 200);
      }),
    );
    final value = await api.consult(parse(xml));
    expect(value.status, InvoiceStatus.current);
    expect(value.efos, '200');
    expect(value.cancellable, 'No cancelable');
  });
  test('Distingue cancelación, 601, 602 y respuestas no fiables', () {
    expect(
      readReceipt(answer('S', 'Cancelado')).status,
      InvoiceStatus.cancelled,
    );
    expect(
      readReceipt(
        answer('N - 602: Comprobante no encontrado.', 'No Encontrado'),
      ).status,
      InvoiceStatus.missing,
    );
    expect(
      () => readReceipt(answer('N - 601: datos inválidos')),
      throwsA(
        isA<LookupFailure>().having(
          (e) => e.message,
          'detalle',
          contains('601'),
        ),
      ),
    );
    for (final value in [
      '<html/>',
      answer('Error'),
      answer('S', 'Otro'),
      answer().replaceFirst('ConsultaResult', 'X'),
      '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><s:Fault/></s:Body></s:Envelope>',
    ]) {
      expect(() => readReceipt(value), fails);
    }
  });
  test(
    'HTTP, desconexión, espera y exceso de tamaño no producen estado fiscal',
    () async {
      for (final run in <MockClientHandler>[
        (r) async => http.Response(answer(), 503),
        (r) async => throw http.ClientException('offline'),
        (r) => Completer<http.Response>().future,
        (r) async => http.Response(' ' * 65537, 200),
      ]) {
        final api = SatLookup(
          clientFactory: () => MockClient(run),
          timeout: const Duration(milliseconds: 100),
        );
        await expectLater(api.consult(parse(xml)), fails);
      }
    },
  );
  test(
    'No consulta al cancelar, evita duplicados y descarta respuestas antiguas',
    () async {
      var calls = 0;
      var selected = false;
      final pending = Completer<http.Response>();
      final model = CfdiModel(
        pick: () async => selected ? parse(xml) : null,
        lookup: SatLookup(
          clientFactory: () => MockClient((r) {
            calls++;
            return pending.future;
          }),
        ),
      );
      await model.select();
      await model.consult();
      selected = true;
      await model.select();
      expect(calls, 0);
      final inFlight = model.consult();
      await model.consult();
      model.clear();
      await model.select();
      pending.complete(http.Response(answer(), 200));
      await inFlight;
      expect(calls, 1);
      expect(model.receipt, isNull);
      model.dispose();
    },
  );
  testWidgets('CFDI se abre desde el menú y se conserva el historial', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('CFDI'));
    await tester.pumpAndSettle();
    expect(find.text('Seleccionar XML'), findsOneWidget);
    await tester.tap(find.byTooltip('Atrás (Alt + ←)'));
    await tester.pumpAndSettle();
    expect(find.text('Seleccionar XML'), findsNothing);
  });
  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('Revisión, error, reintento y limpieza a $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CfdiPage(
              createModel: () => CfdiModel(
                pick: () async => parse(xml),
                lookup: SatLookup(
                  clientFactory: () => MockClient(
                    (r) async => http.Response(
                      ++calls == 1 ? answer('N - 601') : answer(),
                      200,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await tap('Seleccionar XML');
      expect(calls, 0);
      expect(find.text(uuid), findsOneWidget);
      await tap('Consultar al SAT');
      await tap('Volver');
      expect(calls, 0);
      await tap('Consultar al SAT');
      await tap('Enviar consulta al SAT');
      expect(find.textContaining('601'), findsOneWidget);
      await tap('Reintentar');
      await tap('Enviar consulta al SAT');
      expect(find.text('Vigente'), findsOneWidget);
      await tap('Quitar');
      expect(find.text(uuid), findsNothing);
      expect(find.text('Vigente'), findsNothing);
      expect(calls, 2);
    });
  }
}
