import 'dart:convert';

import 'diot_countries.dart';

import '../../../core/validators/rules.dart';

const diotOperations = {
  '04': {'02', '03', '06', '08', '85'},
  '05': {'02', '03', '07'},
  '15': {'87'},
};

List<List<String>> diotRows(String input, {required bool domestic}) {
  final rows = <List<String>>[];
  for (final line in const LineSplitter().convert(input)) {
    if (line.trim().isEmpty) continue;
    final fields = line.split(RegExp(r'\||\t')).map((v) => v.trim()).toList();
    final count = domestic ? 10 : 54;
    if (fields.length != count) {
      throw FormatException(
        'Registro ${rows.length + 1} · Se necesitan $count columnas. Se encontraron ${fields.length}.',
      );
    }
    rows.add(domestic ? expandDomestic(fields) : fields);
  }
  return rows;
}

// Subset of the DIOT v2 layout for domestic providers. The taxpayer must
// choose the final declaration explicitly. Never change an entered amount.
List<String> expandDomestic(List<String> values) {
  const columns = [2, 3, 12, 13, 22, 37, 50, 51, 52, 54];
  if (values.length != columns.length) {
    throw const FormatException(
      'Se requieren diez columnas para la captura nacional.',
    );
  }
  final row = List.filled(54, '')..[0] = '04';
  for (final (i, position) in columns.indexed) {
    row[position - 1] = values[i];
  }
  return row;
}

String validateDiotRow(List<String> row, int index) {
  final fields = List.of(row);
  Never reject(String reason) =>
      throw FormatException('Registro ${index + 1} · $reason');
  if (fields.length != 54 ||
      fields.any((v) => v.contains(RegExp(r'[|\t\r\n]')))) {
    reject('Revisa los separadores de los campos.');
  }

  if (diotOperations[fields[0]]?.contains(fields[1]) != true) {
    reject('Revisa el tercero y el tipo de operación.');
  }
  fields[2] = fields[2].toUpperCase();
  if (fields[0] == '04' && !validRfc(fields[2])) {
    reject('RFC nacional inválido.');
  }
  if (fields[0] == '15' && fields[2] != 'XAXX010101000') {
    reject('El RFC global debe ser XAXX010101000.');
  }
  if (fields[0] != '05' && fields.skip(3).take(4).any((v) => v.isNotEmpty)) {
    reject('Deja vacíos los campos 4 a 7 para un proveedor nacional o global.');
  }
  if (fields[0] == '05') {
    if (fields[2].isNotEmpty && !validRfc(fields[2])) {
      reject('Revisa el RFC opcional del proveedor extranjero.');
    }
    if (fields[3].isEmpty || fields[3].runes.length > 40) {
      reject(
        'Indica la identificación fiscal extranjera de hasta 40 caracteres.',
      );
    }
    if (fields[4].isEmpty || fields[4].runes.length > 300) {
      reject('Indica el nombre extranjero de hasta 300 caracteres.');
    }
    if ((fields[5] == 'ZZZ') != fields[6].isNotEmpty ||
        fields[6].runes.length > 300) {
      reject(
        'Completa la jurisdicción solo para ZZZ, con hasta 300 caracteres.',
      );
    }
  }
  if (fields[0] == '05' && !diotCountries.containsKey(fields[5])) {
    reject('Elige una clave del catálogo DIOT en el campo 6.');
  }
  for (int j = 7; j < 53; j++) {
    if (!RegExp(r'^[0-9]{0,14}$').hasMatch(fields[j])) {
      reject('Usa pesos enteros de hasta 14 dígitos en el campo ${j + 1}.');
    }
  }
  if (!{'01', '02'}.contains(fields.last)) {
    reject('El campo 54 debe indicar 01 o 02.');
  }
  return fields.join('|');
}

String prepareBatch(String input, {required bool diot, bool domestic = false}) {
  if (diot) {
    final rows = diotRows(input, domestic: domestic);
    if (rows.isEmpty) {
      throw const FormatException('Revisa el número de registros.');
    }
    return [for (final (i, row) in rows.indexed) validateDiotRow(row, i)]
        .join('\r\n');
  }
  final lines = const LineSplitter()
      .convert(input)
      .where((line) => line.trim().isNotEmpty)
      .toList();
  if (lines.isEmpty || lines.length > 5000) {
    throw const FormatException('Revisa el número de registros.');
  }
  final output = <String>[];
  int? columns;
  for (final (i, line) in lines.indexed) {
    Never reject(String reason) =>
        throw FormatException('Registro ${i + 1} · $reason');
    final fields = line.split(RegExp(r'\||\t')).map((e) => e.trim()).toList();
    columns ??= fields.length;
    if (fields.length != columns || !{1, 3}.contains(columns)) {
      reject('Usa RFC o RFC, nombre y código postal de forma uniforme.');
    }
    fields[0] = fields[0].toUpperCase();
    if (!validRfc(fields[0])) reject('RFC inválido.');
    if (columns == 3 &&
        (fields[1].isEmpty || !RegExp(r'^\d{5}$').hasMatch(fields[2]))) {
      reject('Revisa el nombre y el código postal.');
    }
    fields.insert(0, '${i + 1}');
    output.add(fields.join('|'));
  }
  return output.join('\r\n');
}
