import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../../core/validators/rules.dart';

const maxReceiptBytes = 5 * 1024 * 1024;
const _sat = 'http://cancelacfd.sat.gob.mx';
const _codes = {
  '201': 'Solicitud recibida, sin confirmación de cancelación',
  '202': 'El folio ya estaba cancelado',
  '203': 'Folio no localizado o ajeno al emisor',
  '204': 'La cancelación no aplica al folio',
  '205': 'Folio inexistente',
  '206': 'El comprobante no pertenece al sector primario',
  '207': 'Revisa el UUID de sustitución',
  '208': 'Solicitud posterior a la fecha de declaración',
  '209': 'Revisa el plazo para la factura global',
  '210': 'Revisa la relación entre los comprobantes',
};

typedef ReceiptEntry = ({String uuid, String code, String answer});
typedef ReceiptInput = ({Uint8List xml, String? draft});

class CancellationReceipt {
  const CancellationReceipt(
    this.rfc,
    this.date,
    this.receiver,
    this.entries,
    this.expected,
    this.signatureNotice,
    this.withholding,
  );
  final String rfc, date;
  final bool receiver, withholding;
  final String signatureNotice;
  final Map<String, ReceiptEntry> entries;
  final Set<String>? expected;

  String description(ReceiptEntry item) => receiver
      ? item.answer
      : withholding
      ? 'Retenciones · código sin interpretar'
      : _codes[item.code] ?? 'Código sin interpretar';
  String match(String uuid) => expected == null
      ? 'Sin comparar'
      : expected!.contains(uuid)
      ? 'En ambos'
      : 'Solo en acuse';
  Set<String> get missing => expected?.difference(entries.keys.toSet()) ?? {};
  String get comparison {
    if (expected == null) return 'Sin comparación con borrador';
    final absent = missing.length;
    final common = expected!.length - absent;
    return '$common en ambos · $absent solo en borrador · ${entries.length - common} solo en acuse';
  }

  String report() {
    final out = StringBuffer(
      'Firma del acuse|Fecha|Rol|RFC|UUID|Código|Lectura local sin verificar firma ni vigencia|Comparación de UUID\n',
    );
    final prefix =
        '$signatureNotice|$date|${receiver ? 'Receptor' : 'Emisor'}|$rfc|';
    for (final e in entries.values) {
      out.writeln(
        '$prefix${e.uuid}|${e.code}|${description(e)}|${match(e.uuid)}',
      );
    }
    for (final id in missing) {
      out.writeln('$prefix$id|||Solo en borrador');
    }
    return out.toString();
  }
}

Never _invalid() => throw const FormatException(
  'Se requiere un acuse XML de cancelación de CFDI o de aceptación y rechazo con folios válidos.',
);
final _uuid = RegExp(r'^[0-9A-F]{8}-(?:[0-9A-F]{4}-){3}[0-9A-F]{12}$');
final _date = RegExp(
  r'^\d{4}-\d\d-\d\dT(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,9})?(?:Z|[+-](?:0\d|1[0-4]):[0-5]\d)?$',
);
final _status = RegExp(r'^\d{3,4}$');

CancellationReceipt readCancellationReceipt(
  ReceiptInput data, {
  bool withholding = false,
}) {
  try {
    if (data.xml.isEmpty || data.xml.length > maxReceiptBytes) {
      _invalid();
    }
    final xml = utf8.decode(data.xml);
    if (xml.contains('<!DOCTYPE') || xml.contains('<!ENTITY')) {
      _invalid();
    }
    final root = XmlDocument.parse(xml).rootElement;
    final receiver = root.name.local == 'AcuseAceptacionRechazo';
    if ((!receiver && root.name.local != 'Acuse') ||
        !{null, '', _sat}.contains(root.name.namespaceUri)) {
      _invalid();
    }
    if (receiver && withholding) {
      throw const FormatException(
        'El acuse del receptor requiere el modo CFDI.',
      );
    }
    final rfc =
        (root.getAttribute(receiver ? 'RfcReceptor' : 'RfcEmisor') ?? '')
            .toUpperCase();
    final date = root.getAttribute('Fecha') ?? '';
    if (!validRfc(rfc) ||
        !_date.hasMatch(date) ||
        DateTime.tryParse(date.substring(0, 10))
                ?.toIso8601String()
                .substring(0, 10) !=
            date.substring(0, 10)) {
      _invalid();
    }
    final entries = <String, ReceiptEntry>{};
    const ds = 'http://www.w3.org/2000/09/xmldsig#';
    String? signature;
    for (final node in root.childElements) {
      if (node.name.local == 'Signature' &&
          node.name.namespaceUri == ds &&
          signature == null) {
        final method = node
            .findElements('SignedInfo', namespaceUri: ds)
            .single
            .findElements('SignatureMethod', namespaceUri: ds)
            .single
            .getAttribute('Algorithm');
        if (method == null ||
            method.isEmpty ||
            node
                .findElements('SignatureValue', namespaceUri: ds)
                .single
                .innerText
                .trim()
                .isEmpty) {
          _invalid();
        }
        signature =
            method == 'http://www.w3.org/2001/04/xmldsig-more#hmac-sha512'
            ? 'HMAC-SHA512 declarado. No se dispone de la clave compartida para verificarlo.'
            : 'Firma declarada sin verificar.';
        continue;
      }
      if (node.name.local != 'Folios' ||
          node.name.namespaceUri != _sat ||
          node.childElements.length != 2 ||
          entries.length >= 10000) {
        _invalid();
      }
      String field(String name) {
        final item = node.findElements(name, namespaceUri: _sat).single;
        if (item.childElements.isNotEmpty) {
          _invalid();
        }
        return item.innerText.trim();
      }

      final uuid = field('UUID').toUpperCase();
      final code = field('EstatusUUID');
      final answer = node.getAttribute('Respuesta') ?? '';
      if (!_uuid.hasMatch(uuid) ||
          entries.containsKey(uuid) ||
          !_status.hasMatch(code)) {
        _invalid();
      }
      if (receiver
          ? !{'Aceptacion', 'Rechazo'}.contains(answer)
          : answer.isNotEmpty) {
        _invalid();
      }
      entries[uuid] = (uuid: uuid, code: code, answer: answer);
    }
    if (entries.isEmpty) {
      _invalid();
    }
    Set<String>? expected;
    // Only the current, app-generated draft is passed here.
    if (!receiver && data.draft != null) {
      final draft = data.draft!;
      final request = XmlDocument.parse(draft).rootElement;
      final ns = withholding
          ? 'http://www.sat.gob.mx/esquemas/retencionpago/1'
          : _sat;
      require(
        request.name.namespaceUri == ns &&
            request.getAttribute('RfcEmisor') == rfc,
        'El acuse y el borrador deben corresponder al mismo emisor.',
      );
      expected = request
          .findAllElements('Folio', namespaceUri: ns)
          .map((e) => e.getAttribute('UUID')!)
          .toSet();
      if (expected.isEmpty) {
        _invalid();
      }
    }
    return CancellationReceipt(
      rfc,
      date,
      receiver,
      entries,
      expected,
      signature ?? 'Sin firma XML en el acuse.',
      withholding,
    );
  } on FormatException catch (e) {
    if (e.source == null) {
      rethrow;
    }
    _invalid();
  } catch (_) {
    _invalid();
  }
}
