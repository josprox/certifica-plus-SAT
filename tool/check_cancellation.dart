import 'dart:io';
import 'dart:convert';

import 'package:sat_certifica/features/cfdi/domain/receiver_reply.dart';

import 'package:xml/xml.dart';
import 'package:sat_certifica/features/cfdi/domain/cancellation.dart';

void main() {
  final ref = jsonDecode(
    File('../python-satcfdi/tests/test_pac_swsapien/test_accept_reject.json')
        .readAsStringSync(),
  );
  final raw = ref['files'][0][1][1] as String;
  final expectedReply = XmlDocument.parse(raw.substring(2, raw.length - 1))
      .rootElement;
  final actualReply = XmlDocument.parse(
    receiverReply((
      receiver: 'EKU9003173C9',
      pac: 'LSO1306189R5',
      date: DateTime(2018, 9, 20, 14, 48, 9),
      rows: 'FD74D156-B9B0-44A5-9906-E08182E8363E|Aceptación',
    )).xml,
  ).rootElement;
  expectedReply
      .findElements(
        'Signature',
        namespaceUri: 'http://www.w3.org/2000/09/xmldsig#',
      )
      .single
      .remove();
  if (actualReply.toXmlString() != expectedReply.toXmlString()) {
    throw StateError('Diferencias en el borrador de respuesta');
  }
  stdout.writeln('Respuesta del receptor coincide antes de la firma');
  for (final withholding in [false, true]) {
    final name = withholding ? 'cancelacionretencion' : 'cancelacion';
    final expected = XmlDocument.parse(
      File('../python-satcfdi/tests/test_create_cancelacion/$name.xml')
          .readAsStringSync(),
    ).rootElement;
    List<String> rows(XmlElement e) =>
        e.childElements.where((x) => x.name.local == 'Folios').map((item) {
          final n = item.childElements.single;
          if (n.name.namespaceUri != e.name.namespaceUri ||
              item.name.namespaceUri != e.name.namespaceUri ||
              n.name.local != 'Folio') {
            throw StateError('Nombre o namespace');
          }
          return [
            'UUID',
            'Motivo',
            'FolioSustitucion',
          ].map((k) => n.getAttribute(k) ?? '').join('|');
        }).toList();
    final input = rows(expected);
    final xml = cancellationDraft((
      issuer: expected.getAttribute('RfcEmisor')!,
      rows: input.join('\n'),
      date: DateTime.parse(expected.getAttribute('Fecha')!),
      withholding: withholding,
    ));
    final actual = XmlDocument.parse(xml).rootElement;
    if (input.isEmpty ||
        actual.name.local != expected.name.local ||
        actual.name.namespaceUri != expected.name.namespaceUri ||
        actual.getAttribute('Fecha') != expected.getAttribute('Fecha') ||
        actual.getAttribute('RfcEmisor') !=
            expected.getAttribute('RfcEmisor') ||
        rows(actual).join('\n').toUpperCase() !=
            input.join('\n').toUpperCase()) {
      throw StateError('Diferencia de contenido en $name');
    }
    stdout.writeln(
      '$name · ${input.length} folios coinciden antes de la firma',
    );
  }
}
