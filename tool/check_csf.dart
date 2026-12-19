import 'dart:io';
import 'dart:convert';

import 'package:sat_certifica/features/public_data/domain/csf.dart';

void main() {
  final dir = Directory('../python-satcfdi/tests');
  final expected = Directory('${dir.path}/test_csf')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'))
      .map((f) => jsonDecode(f.readAsStringSync()) as Map)
      .singleWhere((e) => e.containsKey('Regimenes'));
  int ok = 0, rejected = 0;
  for (final f in Directory(
    '${dir.path}/csf',
  ).listSync().whereType<File>().where((f) => f.path.endsWith('.html'))) {
    final source = f.readAsBytesSync();
    if (!utf8.decode(source).contains('role="gridcell"')) {
      try {
        readCsf(source);
        throw StateError('Página vacía aceptada');
      } on FormatException {
        rejected++;
      }
      continue;
    }
    final rows = readCsf(source);
    for (final key in expected.keys.where(
      (k) => k != 'Regimenes' && !k.startsWith('Fecha'),
    )) {
      if (rows.singleWhere((r) => r.$1 == key).$2 != expected[key]) {
        throw StateError('Diferencia en campo $key');
      }
      ok++;
    }
    if (rows.where((r) => r.$1 == 'Régimen').length !=
        expected['Regimenes'].length) {
      throw StateError('Diferencia de regímenes');
    }
  }
  if (ok == 0 || rejected == 0) throw StateError('Faltan referencias');
  stdout.writeln(
    '$ok campos coincidentes, $rejected página sin datos rechazada.',
  );
}
