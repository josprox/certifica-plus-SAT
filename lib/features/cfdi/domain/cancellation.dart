import 'dart:convert';

import 'package:xml/xml.dart';

import '../../../core/validators/rules.dart';

typedef CancellationInput = ({
  String issuer,
  String rows,
  bool withholding,
  DateTime date,
});
final _uuid = RegExp(r'^[0-9A-F]{8}-(?:[0-9A-F]{4}-){3}[0-9A-F]{12}$');

String cancellationDraft(CancellationInput data) {
  final rfc = data.issuer.trim().toUpperCase();
  require(validRfc(rfc), 'Verifica el RFC del emisor.');
  final ns = data.withholding
      ? 'http://www.sat.gob.mx/esquemas/retencionpago/1'
      : 'http://cancelacfd.sat.gob.mx';
  final entries = <Map<String, String>>[];
  final seen = <String>{};
  for (final (i, row) in const LineSplitter().convert(data.rows).indexed) {
    if (row.trim().isEmpty) continue;
    final f = row
        .toUpperCase()
        .split(RegExp(r'[|\t]'))
        .map((s) => s.trim())
        .toList();
    void check(bool condition, String msg) =>
        require(condition, 'Fila ${i + 1} · $msg');
    check(
      f.length == 2 || f.length == 3,
      'Usa UUID, motivo y, si aplica, sustituto.',
    );
    check(_uuid.hasMatch(f.first), 'Folio inválido.');
    check(seen.add(f.first), 'Folio repetido.');
    check(
      {'01', '02', '03', '04'}.contains(f[1]),
      'Se requiere un motivo de 01 a 04.',
    );
    final replacement = f.length == 3 ? f.last : '';
    if (f[1] == '01') {
      check(
        _uuid.hasMatch(replacement) && replacement != f.first,
        'El motivo 01 requiere un UUID sustituto distinto.',
      );
    } else {
      check(replacement.isEmpty, 'Solo el motivo 01 admite sustitución.');
    }
    entries.add({
      'UUID': f.first,
      'Motivo': f[1],
      if (replacement.isNotEmpty) 'FolioSustitucion': replacement,
    });
    check(entries.length <= 10000, 'Máximo 10,000 folios en el borrador.');
  }
  require(entries.isNotEmpty, 'Agrega al menos un folio.');
  require(
    !entries.any((e) => seen.contains(e['FolioSustitucion'])),
    'Un sustituto también figura entre los folios por cancelar. Revisa el lote.',
  );
  final xml = XmlBuilder();
  xml.processing('xml', 'version="1.0" encoding="UTF-8"');
  xml.comment(' BORRADOR SIN FIRMA. NO CANCELA DOCUMENTOS. ');
  xml.element(
    'Cancelacion',
    attributes: {
      'xmlns': ns,
      'RfcEmisor': rfc,
      'Fecha': data.date.toIso8601String().split('.').first,
    },
    nest: () {
      for (final item in entries) {
        xml.element(
          'Folios',
          nest: () {
            xml.element('Folio', attributes: item);
          },
        );
      }
    },
  );
  return xml.buildDocument().toXmlString(pretty: true);
}
