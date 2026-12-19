import 'dart:convert';

import 'acknowledgment.dart';
import 'cove.dart';
import 'customs.dart';

import 'dart:typed_data';

import 'package:xml/xml.dart';

const _wsdl = 'http://schemas.xmlsoap.org/wsdl/';
const _soap = 'http://schemas.xmlsoap.org/soap/envelope/';
const _soap12 = 'http://www.w3.org/2003/05/soap-envelope';
const _ped =
    'http://www.ventanillaunica.gob.mx/ventanilla/pedimentos/ws/service/server/';

enum TradeService {
  acknowledgments(
    'Consulta de acuses',
    'ventanilla-acuses-HA/ConsultaAcusesServiceWS',
    'http://www.ventanillaunica.gob.mx/ws/consulta/acuses/',
  ),
  declaration(
    'Pedimento completo',
    'ventanilla-ws-pedimentos/ConsultarPedimentoCompletoService',
    '${_ped}consultarpedimentocompleto/',
  ),
  item(
    'Partida de pedimento',
    'ventanilla-ws-pedimentos/ConsultarPartidaService',
    '${_ped}consultarpartida/',
  ),
  document(
    'E-Document / COVE',
    'ventanilla/ConsultarEdocumentService',
    'http://www.ventanillaunica.gob.mx/cove/ws/service/',
  ),
  value(
    'Manifestación de valor',
    'IngresoManifestacionImpl/IngresoManifestacionService',
    'http://ws.ingresomanifestacion.manifestacion.www.ventanillaunica.gob.mx',
  );

  const TradeService(this.title, this.path, this.namespace);
  final String title, path, namespace;
  Uri get wsdl => Uri.parse(
    'https://${this == value ? "privados" : "www"}.ventanillaunica.gob.mx/$path?wsdl',
  );
}

XmlElement _root(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > 5242880) {
    throw const FormatException('Elige un XML de hasta 5 MB.');
  }
  final source = utf8.decode(bytes);
  if (source.contains('<!DOCTYPE') || source.contains('<!ENTITY')) {
    throw const FormatException('No se admiten declaraciones externas.');
  }
  return XmlDocument.parse(source).rootElement;
}

typedef TradeOperation = ({String name, String output, String namespace});

class TradeContract {
  const TradeContract(this.service, this.operations, this.alternateAddress);
  final TradeService service;
  final List<TradeOperation> operations;
  final bool alternateAddress;
}

String _resolve(XmlElement e, String prefix) {
  for (XmlNode? n = e; n is XmlElement; n = n.parent) {
    for (final a in n.attributes) {
      if (a.name.qualified == (prefix.isEmpty ? 'xmlns' : 'xmlns:$prefix')) {
        return a.value;
      }
    }
  }
  throw const FormatException('Prefijo sin declarar en el contrato.');
}

TradeContract parseContract((TradeService, Uint8List) args) {
  final (service, bytes) = args;
  final root = _root(bytes);
  Iterable<XmlElement> tags(XmlElement e, String tag) =>
      e.findElements(tag, namespaceUri: _wsdl);
  if (root.name.local != 'definitions' ||
      root.name.namespaceUri != _wsdl ||
      root.getAttribute('targetNamespace') != service.namespace ||
      !tags(
        root,
        'service',
      ).any((s) => s.getAttribute('name') == service.path.split('/').last)) {
    throw const FormatException(
      'El WSDL no corresponde al servicio seleccionado.',
    );
  }
  final ops = <TradeOperation>[];
  for (final port in tags(root, 'portType')) {
    for (final op in tags(port, 'operation')) {
      final ref = tags(op, 'output').single.getAttribute('message')!.split(':');
      if (_resolve(op, ref.length == 2 ? ref.first : '') != service.namespace) {
        throw const FormatException('Referencia de mensaje no admitida.');
      }
      final message = tags(
        root,
        'message',
      ).singleWhere((m) => m.getAttribute('name') == ref.last);
      final part = tags(message, 'part').single;
      final qname = part.getAttribute('element')!.split(':');
      final namespace = _resolve(part, qname.length == 2 ? qname.first : '');
      if (!namespace.startsWith('http://www.ventanillaunica.gob.mx/') &&
          namespace != service.namespace) {
        throw const FormatException(
          'Espacio de nombres de respuesta desconocido.',
        );
      }
      final safeName = RegExp(r'^[A-Za-z_][A-Za-z0-9_.-]{0,150}$');
      if (qname.length > 2 ||
          !safeName.hasMatch(qname.last) ||
          !safeName.hasMatch(op.getAttribute('name') ?? '') ||
          namespace.contains(RegExp(r'["<>&]'))) {
        throw const FormatException('El contrato contiene nombres inválidos.');
      }
      ops.add((
        name: op.getAttribute('name')!,
        output: qname.last,
        namespace: namespace,
      ));
    }
  }
  if (ops.isEmpty) throw const FormatException('Contrato sin operaciones.');
  final alternate = root
      .findAllElements(
        'address',
        namespaceUri: 'http://schemas.xmlsoap.org/wsdl/soap/',
      )
      .any((n) {
        final uri = Uri.tryParse(n.getAttribute('location') ?? '');
        return uri == null ||
            uri.scheme != 'https' ||
            uri.host != service.wsdl.host ||
            uri.port != 443 ||
            uri.path != service.wsdl.path;
      });
  return TradeContract(service, ops, alternate);
}

class TradeReport {
  const TradeReport(this.label, this.fields, {this.fault = false});
  final String label;
  final List<String> fields;
  final bool fault;
}

TradeReport readReply((TradeContract?, Uint8List) args) {
  final root = _root(args.$2);
  final ns = root.name.namespaceUri;
  if (!{_soap, _soap12}.contains(ns) || root.name.local != 'Envelope') {
    throw const FormatException('Se requiere una respuesta SOAP 1.1 o 1.2.');
  }
  final bodies = root.findElements('Body', namespaceUri: ns);
  if (bodies.length != 1 || bodies.single.childElements.length != 1) {
    throw const FormatException(
      'La respuesta debe tener un solo cuerpo y un resultado.',
    );
  }
  final result = bodies.single.childElements.single;
  if (result.name.local == 'Fault' && result.name.namespaceUri == ns) {
    final code = ns == _soap
        ? result.getElement('faultcode')?.innerText
        : result
              .getElement('Code', namespaceUri: ns)
              ?.getElement('Value', namespaceUri: ns)
              ?.innerText;
    return TradeReport('Error SOAP', [
      if (code != null && RegExp(r'^[a-zA-Z0-9:._-]{1,80}$').hasMatch(code))
        code,
    ], fault: true);
  }
  final matches = args.$1?.operations
      .where(
        (o) =>
            o.namespace == result.name.namespaceUri &&
            o.output == result.name.local,
      )
      .toList();
  if (matches == null || matches.isEmpty) {
    throw const FormatException(
      'La respuesta no coincide con el contrato de este servicio.',
    );
  }
  if (args.$1!.service == TradeService.acknowledgments) {
    if (result.name.local != 'responseConsultaAcuses' ||
        result.name.namespaceUri != TradeService.acknowledgments.namespace) {
      throw const FormatException(
        'La respuesta no corresponde a la consulta de acuses.',
      );
    }
    final ack = parseAcknowledgment(result);
    return TradeReport(ack.label, ack.fields, fault: ack.error);
  }
  if (args.$1!.service == TradeService.document) {
    final cove = readCove(result);
    return TradeReport(cove.label, cove.fields, fault: cove.error);
  }
  final allowed = switch (args.$1!.service) {
    TradeService.item => const {'consultarPartidaRespuesta'},
    TradeService.declaration => const {'consultarPedimentoCompletoRespuesta'},
    TradeService.value => const {
      'registroManifestacionResponse',
      'actualizarManifestacionResponse',
    },
    _ => const <String>{},
  };
  if (!allowed.contains(result.name.local)) {
    throw const FormatException(
      'El XML no corresponde al servicio seleccionado.',
    );
  }
  final customs = readCustoms(result);
  return TradeReport(customs.label, customs.fields, fault: customs.error);
}
