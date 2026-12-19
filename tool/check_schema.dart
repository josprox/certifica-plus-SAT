import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';
import 'package:sat_certifica/features/audit/domain/chain.dart';
import 'package:sat_certifica/features/audit/domain/schema.dart';

void main() {
  final cases = jsonDecode(File('build/schema.json').readAsStringSync()) as Map;
  final rules = SchemaRules(File('assets/sat/schema.gz').readAsBytesSync());
  var total = 0, valid = 0;
  for (final item in cases.entries) {
    final root = readFiscalXml(
      File('../${item.key}').readAsBytesSync(),
    );
    final nodes = [
      root,
      ...root.descendants.whereType<XmlElement>(),
    ].where(rules.supports).toList();
    if (nodes.length != item.value.length) {
      throw StateError('Cantidad de nodos');
    }
    for (var i = 0; i < nodes.length; i++) {
      final errors = rules.check(nodes[i], complements: false);
      if (errors.isEmpty != item.value[i]) {
        stderr.writeln('${item.key} ${nodes[i].name.local} ${errors.take(2)}');
        exitCode = 1;
      }
      total++;
      if (errors.isEmpty) valid++;
    }
  }
  if (total == 0 || valid == total) throw StateError('Faltan pruebas.');
  stdout.writeln(
    '$total comparaciones, $valid aceptados, ${total - valid} rechazados',
  );
}
