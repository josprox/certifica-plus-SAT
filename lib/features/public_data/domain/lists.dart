import 'dart:convert';
import 'dart:typed_data';

import '../../../core/validators/rules.dart';

List<String> csvFields(String row) {
  final fields = <String>[];
  final field = StringBuffer();
  bool quoted = false;
  for (int i = 0; i < row.length; i++) {
    final c = row[i];
    if (c == '"') {
      if (quoted && i + 1 < row.length && row[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (c == ',' && !quoted) {
      fields.add(field.toString().trim());
      field.clear();
    } else {
      field.write(c);
    }
  }
  if (quoted) throw const FormatException('Fila CSV incompleta.');
  return [...fields, field.toString().trim()];
}

class PublicationIndex {
  final Map<String, Set<String>> entries;
  final String? date;
  final int skipped;
  const PublicationIndex(this.entries, this.date, this.skipped);
  static Set<String> codesFor(String text) {
    final codes = text
        .toUpperCase()
        .split(RegExp(r'[\s,;]+'))
        .where((e) => e.isNotEmpty)
        .toSet();
    if (codes.isEmpty ||
        codes.length > 5000 ||
        codes.any((code) => !validRfc(code))) {
      throw const FormatException(
        'Escribe entre 1 y 5,000 RFC válidos, separados por espacios o líneas.',
      );
    }
    return codes;
  }

  List<String> search(String text) {
    return [
      for (final code in codesFor(text))
        '$code · ${entries[code]?.join(", ") ?? "Sin coincidencia en este archivo"}',
    ];
  }
}

Iterable<String> _records(String text) sync* {
  int start = 0;
  bool quoted = false;
  for (int i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit == 34) quoted = !quoted;
    if (!quoted && (unit == 10 || unit == 13)) {
      if (i > start) yield text.substring(start, i);
      start = i + 1;
    }
  }
  if (start < text.length) yield text.substring(start);
}

PublicationIndex indexPublication(Uint8List bytes) {
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    const cp1252 = '€\uFFFD‚ƒ„…†‡ˆ‰Š‹Œ\uFFFDŽ\uFFFD\uFFFD‘’“”•–—˜™š›œ\uFFFDžŸ';
    text = latin1
        .decode(bytes)
        .replaceAllMapped(
          RegExp(r'[\x80-\x9f]'),
          (m) => cp1252[m[0]!.codeUnitAt(0) - 128],
        );
  }
  final rows = _records(text);
  final result = <String, Set<String>>{};
  int key = -1, status = -1, skipped = 0;
  String? date;
  for (final row in rows) {
    if (row.trim().isEmpty) continue;
    if (key < 0) {
      date ??= RegExp(r'\d{1,2} de [a-zA-Z]+ de \d{4}')
          .firstMatch(row)
          ?.group(0);
      if (!row.toUpperCase().contains('RFC')) continue;
      final names = csvFields(row).map((e) => e.toUpperCase()).toList();
      key = names.indexOf('RFC');
      status = names.indexWhere(
        (name) =>
            name.startsWith('SITUACI') ||
            name.startsWith('SUPUESTO') ||
            name.startsWith('MOTIVO'),
      );
      if (status < 0) key = -1;
      continue;
    }
    try {
      final fields = csvFields(row);
      if (fields.length <= key || fields.length <= status) {
        skipped++;
        continue;
      }
      final rfc = fields[key].replaceAll(RegExp(r'\s+'), '').toUpperCase();
      if (!RegExp(r'^[A-ZÑ&]{3,4}\d{6}[0-9A-Z]{3}$').hasMatch(rfc)) {
        skipped++;
        continue;
      }
      (result[rfc] ??= <String>{}).add(
        fields[status].isEmpty
            ? 'Publicado sin motivo indicado'
            : fields[status],
      );
    } on FormatException {
      skipped++;
    }
  }
  if (key < 0 || result.isEmpty) {
    throw const FormatException(
      'No se encontraron columnas de RFC y situación con datos válidos.',
    );
  }
  return PublicationIndex(result, date, skipped);
}
