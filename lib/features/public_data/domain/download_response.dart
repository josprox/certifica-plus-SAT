import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'packages.dart';

const _service = 'http://DescargaMasivaTerceros.sat.gob.mx';
const _soap = 'http://schemas.xmlsoap.org/soap/envelope/';
const _states = [
  '',
  'Aceptada',
  'En proceso',
  'Terminada',
  'Error',
  'Rechazada',
  'Vencida',
];
final _id = RegExp(r'^[a-zA-Z0-9_-]{1,128}$');
final _code = RegExp(r'^\d{3,5}$');

class DownloadResponse {
  const DownloadResponse(
    this.summary, {
    this.ids = const [],
    this.index,
    this.expected,
    this.requestId,
  });
  final String summary;
  final List<String> ids;
  final PackageIndex? index;
  final int? expected;
  final String? requestId;
}

Never _invalid() => throw const FormatException(
  'Revisa el XML de respuesta de descarga masiva. Se admite solicitud, verificación o entrega de paquete.',
);

XmlElement _one(XmlElement parent, String name, [String ns = _service]) {
  final child = parent.childElements.single;
  if (child.name.local != name || child.name.namespaceUri != ns) _invalid();
  return child;
}

DownloadResponse readDownloadResponse(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > maxPackageBytes) _invalid();
  try {
    final xml = utf8.decode(bytes);
    if (xml.contains('<!DOCTYPE') || xml.contains('<!ENTITY')) _invalid();
    final root = XmlDocument.parse(xml).rootElement;
    if (root.name.local != 'Envelope' || root.name.namespaceUri != _soap) {
      _invalid();
    }
    final body = root.findElements('Body', namespaceUri: _soap).single;
    final response = body.childElements.single;
    if (response.name.namespaceUri != _service) _invalid();
    if (response.name.local == 'RespuestaDescargaMasivaTercerosSalida') {
      final header = root.findElements('Header', namespaceUri: _soap).single;
      final status =
          header
              .findElements('respuesta', namespaceUri: _service)
              .single
              .getAttribute('CodEstatus') ??
          '';
      if (!_code.hasMatch(status)) _invalid();
      if (status != '5000') {
        return DownloadResponse(
          'Entrega con código $status. Se omitió el paquete.',
        );
      }
      final payload = _one(response, 'Paquete');
      if (payload.childElements.isNotEmpty) _invalid();
      final encoded = payload.innerText.replaceAll(RegExp(r'\s+'), '');
      if (encoded.contains('%') || !encoded.startsWith('UEsD')) _invalid();
      final index = readPackage(('paquete.zip', base64.decode(encoded)));
      return DownloadResponse(
        'Paquete agregado al cruce · ${index.length} registros',
        index: index,
      );
    }
    final operation = switch (response.name.local) {
      'SolicitaDescargaEmitidosResponse' => 'SolicitaDescargaEmitidos',
      'SolicitaDescargaRecibidosResponse' => 'SolicitaDescargaRecibidos',
      'SolicitaDescargaFolioResponse' => 'SolicitaDescargaFolio',
      'VerificaSolicitudDescargaResponse' => 'VerificaSolicitudDescarga',
      _ => _invalid(),
    };
    final result = _one(response, '${operation}Result');
    final code = result.getAttribute('CodEstatus') ?? '';
    if (!_code.hasMatch(code)) _invalid();
    if (code != '5000') {
      return DownloadResponse(
        'Operación con código $code. Revisa la respuesta original.',
      );
    }
    if (operation != 'VerificaSolicitudDescarga') {
      final id = result.getAttribute('IdSolicitud') ?? '';
      if (!_id.hasMatch(id)) _invalid();
      return DownloadResponse('Solicitud recibida · $id',requestId:id);
    }
    if (!RegExp(r'^[1-6]$')
            .hasMatch(result.getAttribute('EstadoSolicitud') ?? '') ||
        !RegExp(r'^[0-9]{1,10}$')
            .hasMatch(result.getAttribute('NumeroCFDIs') ?? '')) {
      _invalid();
    }
    final state =
        int.tryParse(result.getAttribute('EstadoSolicitud') ?? '') ?? 0;
    final count = int.tryParse(result.getAttribute('NumeroCFDIs') ?? '') ?? -1;
    final detail = result.getAttribute('CodigoEstadoSolicitud');
    if (state < 1 ||
        state > 6 ||
        count < 0 ||
        (detail != null && !_code.hasMatch(detail))) {
      _invalid();
    }
    final ids = <String>{};
    final distinct = <String>{};
    for (final item in result.childElements) {
      if (item.name.local != 'IdsPaquetes' ||
          item.name.namespaceUri != _service ||
          item.childElements.isNotEmpty) {
        _invalid();
      }
      for (final part in item.innerText.split(',')) {
        final id = part.trim();
        if (!_id.hasMatch(id) ||
            !distinct.add(id.toUpperCase()) ||
            !ids.add(id) ||
            ids.length > maxEntries) {
          _invalid();
        }
      }
    }
    final label = _states[state];
    final suffix = detail == null ? '' : ' · Código $detail';
    return DownloadResponse(
      '$label$suffix · $count comprobantes · ${ids.length} paquetes',
      ids: ids.toList(),
      expected:
          state == 3 &&
              (detail == null || detail == '5000') &&
              count > 0 &&
              ids.isNotEmpty
          ? count
          : null,
    );
  } on FormatException catch (e) {
    if (e.source == null) rethrow;
    _invalid();
  } catch (_) {
    _invalid();
  }
}
