import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../../core/validators/rules.dart';

const _host = 'siat.sat.gob.mx';
const _path = '/app/qr/faces/pages/mobile/validadorqr.jsf';

class CifReference {
  final String rfc, id;
  const CifReference._(this.rfc, this.id);
  Uri get uri =>
      Uri.https(_host, _path, {'D1': '10', 'D2': '1', 'D3': '${id}_$rfc'});
  factory CifReference.parse(String text) {
    final input = text.trim();
    String key = input;
    if (input.contains(':')) {
      final u = Uri.tryParse(input);
      if (u == null ||
          u.scheme != 'https' ||
          u.host != _host ||
          u.path != _path ||
          u.userInfo.isNotEmpty ||
          u.hasPort ||
          u.hasFragment ||
          u.queryParametersAll.length != 3 ||
          u.queryParametersAll.values.any((v) => v.length != 1) ||
          u.queryParameters['D1'] != '10' ||
          u.queryParameters['D2'] != '1') {
        throw const FormatException(
          'Solo se acepta la liga HTTPS del validador de cédulas del SAT.',
        );
      }
      key = u.queryParameters['D3'] ?? '';
    }
    final parts = key.toUpperCase().split('_');
    if (parts.length != 2 ||
        !RegExp(r'^\d{11}$').hasMatch(parts.first) ||
        !validRfc(parts.last)) {
      throw const FormatException(
        'Revisa el idCIF de 11 dígitos y el RFC separados por un guion bajo.',
      );
    }
    return CifReference._(parts.last, parts.first);
  }
}

// Only read the table rows of the saved SIAT page. Never render HTML,
// load scripts or follow links from an imported document.
List<(String, String)> readCsf(Uint8List data) {
  if (data.isEmpty || data.length > 2097152) {
    throw const FormatException('Selecciona una página de hasta 2 MB.');
  }
  final text = utf8.decode(data);
  final rows = <(String, String)>[];
  for (final fragment in text.split('<tr ')) {
    if (!fragment.contains('font-weight: bold;') ||
        !fragment.contains('role="gridcell"')) {
      continue;
    }
    final end = fragment.indexOf('</tr>');
    if (end < 0 ||
        end > 8192 ||
        fragment.contains('<!ENTITY') ||
        fragment.contains('<!DOCTYPE')) {
      continue;
    }
    final row = XmlDocument.parse(
      '<tr ${fragment.substring(0, end)}</tr>'.replaceAll('&nbsp;', ' '),
    ).rootElement;
    final cells = row.findElements('td').toList();
    if (cells.length != 2 ||
        cells.last.getAttribute('role') != 'gridcell' ||
        cells.last.getAttribute('style') != 'text-align:left;') {
      continue;
    }
    final key = cells.first.innerText.trim().replaceFirst(RegExp(r':$'), '');
    if (key.isNotEmpty) rows.add((key, cells.last.innerText.trim()));
    if (rows.length > 150) {
      throw const FormatException('Demasiados campos en la página.');
    }
  }
  if (rows.isEmpty) {
    throw const FormatException(
      'No se encontraron campos en el formato de respuesta SIAT conocido.',
    );
  }
  return rows;
}
