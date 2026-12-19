import 'dart:io';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';
import 'package:sat_certifica/features/audit/domain/chain.dart';

void main() {
  final cases = jsonDecode(File('build/chains.json').readAsStringSync()) as Map;
  final rules = ChainRules(File('assets/sat/chains.json').readAsStringSync());
  final stamps =
      jsonDecode(File('build/stamps.json').readAsStringSync()) as Map;
  final seals = jsonDecode(File('build/seals.json').readAsStringSync()) as Map;
  if (cases.isEmpty || stamps.isEmpty || seals.isEmpty) {
    throw StateError('Faltan referencias.');
  }
  final counts = <String, int>{};
  for (final item in cases.entries) {
    try {
      final root = readFiscalXml(
        File('../${item.key}').readAsBytesSync(),
      );
      final chain = rules.generate(root);
      if (sha256.convert(utf8.encode(chain)).toString() != item.value) {
        stdout.writeln('Diferencia ${item.key}');
        exitCode = 1;
        continue;
      }
      if (stamps.containsKey(item.key)) {
        final stamp = root
            .findAllElements(
              'TimbreFiscalDigital',
              namespaceUri: 'http://www.sat.gob.mx/TimbreFiscalDigital',
            )
            .single;
        if (sha256.convert(utf8.encode(rules.generate(stamp))).toString() !=
            stamps[item.key]) {
          stdout.writeln('Diferencia en timbre ${item.key}');
          exitCode = 1;
        }
      }
      if (seals.containsKey(item.key) &&
          checkSeal(root, chain).startsWith('Firma verificada') !=
              seals[item.key]) {
        stdout.writeln('Diferencia de firma ${item.key}');
        exitCode = 1;
      }
      final status =
          '${root.getAttribute("Version")} ${checkSeal(root, chain)}';
      counts[status] = (counts[status] ?? 0) + 1;
    } catch (e) {
      stdout.writeln(
        '${item.key} ${e is FormatException ? e.message : e.runtimeType}',
      );
      exitCode = 1;
    }
  }
  stdout.writeln(counts);
  if (exitCode == 0) {
    stdout.writeln(
      'Coincidencias: ${cases.length} originales, ${stamps.length} timbres, ${seals.length} firmas.',
    );
  }
}
