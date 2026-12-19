import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../domain/cfdi.dart';
import '../domain/environment.dart';

const _soap = 'http://schemas.xmlsoap.org/soap/envelope/';
const _service = 'http://tempuri.org/';
const _contract =
    'http://schemas.datacontract.org/2004/07/Sat.Cfdi.Negocio.ConsultaCfdi.Servicio';
const _invalid = LookupFailure(
  'Respuesta inesperada del servicio. No se pudo confirmar el estado.',
);

String envelope(Cfdi invoice) {
  final expression =
      '?re=${invoice.issuer}&rr=${invoice.recipient}&tt=${invoice.total}&id=${invoice.uuid}&fe=${invoice.sealEnd}';
  return '<s:Envelope xmlns:s="$_soap"><s:Body><Consulta xmlns="$_service">'
      '<expresionImpresa>${XmlText(expression).toXmlString()}</expresionImpresa>'
      '</Consulta></s:Body></s:Envelope>';
}

Receipt readReceipt(String xml) {
  try {
    if (xml.contains('<!DOCTYPE') || xml.contains('<!ENTITY')) throw _invalid;
    final root = XmlDocument.parse(xml).rootElement;
    if (root.name.local != 'Envelope' || root.name.namespaceUri != _soap) {
      throw _invalid;
    }
    final body = root.findElements('Body', namespaceUri: _soap).single;
    if (body.getElement('Fault', namespaceUri: _soap) != null) {
      throw const LookupFailure(
        'El servicio devolvió un error. Intenta más tarde.',
      );
    }
    final result = body
        .findElements('ConsultaResponse', namespaceUri: _service)
        .single
        .findElements('ConsultaResult', namespaceUri: _service)
        .single;
    String field(String key) =>
        result
            .findElements(key, namespaceUri: _contract)
            .singleOrNull
            ?.innerText
            .trim() ??
        '';
    final code = field('CodigoEstatus');
    if (RegExp(r'^N\s*-?\s*601\b').hasMatch(code)) {
      throw const LookupFailure(
        'Consulta rechazada (601). Revisa los datos y el ambiente seleccionado.',
      );
    }
    if (RegExp(r'^N\s*-?\s*602\b').hasMatch(code)) {
      return const Receipt(InvoiceStatus.missing);
    }
    if (!RegExp(r'^S\b').hasMatch(code)) throw _invalid;
    final status = switch (field('Estado').toLowerCase()) {
      'vigente' => InvoiceStatus.current,
      'cancelado' => InvoiceStatus.cancelled,
      _ => throw _invalid,
    };
    return Receipt(
      status,
      cancellable: field('EsCancelable'),
      cancellation: field('EstatusCancelacion'),
      efos: field('ValidacionEFOS'),
    );
  } on LookupFailure {
    rethrow;
  } catch (_) {
    throw _invalid;
  }
}

class SatLookup implements CfdiLookup {
  SatLookup({
    this.environment = CfdiEnvironment.production,
    this.clientFactory = http.Client.new,
    this.timeout = const Duration(seconds: 20),
  });
  final http.Client Function() clientFactory;
  final Duration timeout;
  final CfdiEnvironment environment;

  Future<Receipt> _send(http.Client client, Cfdi invoice) async {
    final request = http.Request('POST', environment.endpoint)
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'text/xml',
        'SOAPAction': '"${_service}IConsultaCFDIService/Consulta"',
        'Content-Type': 'text/xml; charset=utf-8',
      })
      ..bodyBytes = utf8.encode(envelope(invoice));
    final response = await client.send(request);
    if (response.statusCode != 200) {
      throw const LookupFailure('Servicio no disponible. Intenta más tarde.');
    }
    final bytes = <int>[];
    await for (final part in response.stream) {
      if (bytes.length + part.length > 65536) throw _invalid;
      bytes.addAll(part);
    }
    return readReceipt(utf8.decode(bytes));
  }

  @override
  Future<Receipt> consult(Cfdi invoice) async {
    if (environment == CfdiEnvironment.production &&
        (SandboxExample.values.any(
              (item) => item.invoice.uuid == invoice.uuid.toLowerCase(),
            ) ||
            invoice.uuid == '00000000-0000-4000-8000-000000000001')) {
      throw const LookupFailure(
        'Este folio pertenece a una prueba. No se enviará al SAT.',
      );
    }
    final client = clientFactory();
    try {
      return await _send(client, invoice).timeout(timeout);
    } on TimeoutException {
      throw const LookupFailure(
        'El servicio tardó demasiado en responder. Vuelve a intentarlo.',
      );
    } on LookupFailure {
      rethrow;
    } catch (_) {
      throw const LookupFailure(
        'No se pudo conectar con el servicio. Revisa tu conexión.',
      );
    } finally {
      client.close();
    }
  }
}
