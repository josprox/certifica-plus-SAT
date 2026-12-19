import 'dart:convert';

import 'package:xml/xml.dart';

import '../../../core/validators/rules.dart';

typedef ReplyInput = ({
  String receiver,
  String pac,
  String rows,
  DateTime date,
});
typedef ReplyDraft = ({String xml, int accepted, int rejected});

ReplyDraft receiverReply(ReplyInput input) {
  final receiver = input.receiver.trim().toUpperCase(),
      pac = input.pac.trim().toUpperCase();
  require(validRfc(receiver), 'Verifica el RFC del receptor.');
  require(validRfc(pac), 'Verifica el RFC del PAC que envía la solicitud.');
  final uuid = RegExp(r'^[0-9A-F]{8}-(?:[0-9A-F]{4}-){3}[0-9A-F]{12}$');
  final replies = <String, String>{};
  var accepted = 0;
  for (final (i, line) in const LineSplitter().convert(input.rows).indexed) {
    if (line.trim().isEmpty) {
      continue;
    }
    final fields = line
        .split(RegExp(r'[|\t]'))
        .map((s) => s.trim().toUpperCase())
        .toList();
    final row = 'Fila ${i + 1}';
    require(
      fields.length == 2 && uuid.hasMatch(fields.first),
      '$row · Revisa el UUID y la respuesta.',
    );
    require(
      !replies.containsKey(fields.first),
      '$row · El folio ya tiene una respuesta.',
    );
    final answer = switch (fields.last) {
      'ACEPTACION' || 'ACEPTACIÓN' => 'Aceptacion',
      'RECHAZO' => 'Rechazo',
      _ => throw FormatException('$row · Escribe Aceptación o Rechazo.'),
    };
    if (answer == 'Aceptacion') {
      accepted++;
    }
    replies[fields.first] = answer;
    require(replies.length <= 10000, 'El borrador admite hasta 10,000 folios.');
  }
  require(replies.isNotEmpty, 'Agrega un folio y su respuesta.');
  final xml = XmlBuilder();
  xml.processing('xml', 'version="1.0" encoding="UTF-8"');
  xml.comment(' BORRADOR SIN FIRMA. NO ENVÍA RESPUESTAS. ');
  xml.element(
    'SolicitudAceptacionRechazo',
    attributes: {
      'xmlns': 'http://cancelacfd.sat.gob.mx',
      'xmlns:xsd': 'http://www.w3.org/2001/XMLSchema',
      'xmlns:xsi': 'http://www.w3.org/2001/XMLSchema-instance',
      'RfcReceptor': receiver,
      'RfcPacEnviaSolicitud': pac,
      'Fecha': input.date.toIso8601String().split('.').first,
    },
    nest: () {
      for (final item in replies.entries) {
        xml.element(
          'Folios',
          nest: () {
            xml.element('UUID', nest: item.key);
            xml.element('Respuesta', nest: item.value);
          },
        );
      }
    },
  );
  return (
    xml: xml.buildDocument().toXmlString(),
    accepted: accepted,
    rejected: replies.length - accepted,
  );
}
