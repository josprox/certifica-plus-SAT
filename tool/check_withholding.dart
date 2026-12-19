import 'dart:io';

import 'package:xml/xml.dart';
import 'package:sat_certifica/features/cfdi/data/withholding.dart';
import 'package:sat_certifica/shared/qr_decoder.dart';

import 'qr_fixture.dart';

void main() {
  int images = 0, partial = 0, failures = 0, mismatches = 0;
  final counts = <String, int>{};
  for (final base in [
    '../python-satcfdi/tests',
    '../ejemplos/CfdiUtils/tests',
  ]) {
    for (final file in Directory(
      base,
    ).listSync(recursive: true, followLinks: false).whereType<File>()) {
      if (!file.path.endsWith('.xml') || file.lengthSync() > 5242880) {
        continue;
      }
      final raw = file.readAsBytesSync();
      XmlElement root;
      try {
        root = XmlDocument.parse(file.readAsStringSync()).rootElement;
      } catch (_) {
        continue;
      }
      if (root.name.local != 'Retenciones' ||
          root
              .findAllElements(
                'TimbreFiscalDigital',
                namespaceUri: 'http://www.sat.gob.mx/TimbreFiscalDigital',
              )
              .isEmpty) {
        continue;
      }
      try {
        final item = readWithholdingXml(raw);
        final key =
            '${item.version} · ${item.recipient == null ? "extranjero" : "nacional"}';
        counts[key] = (counts[key] ?? 0) + 1;
        if (item.sealEnd == null) {
          partial++;
          continue;
        }
        final recipient = item.recipient != null
            ? '&rr=${item.recipient}'
            : item.foreignId == null
            ? ''
            : '&nr=${item.foreignId}';
        final url =
            '$withholdingPortal?id=${item.uuid}&re=${item.issuer}&tt=${item.total}&fe=${item.sealEnd}$recipient';
        final parsed = readWithholdingLink(
          decodeQrImage(qrFixture(url, jpeg: images.isOdd)),
        );
        final stamp = root
            .findAllElements(
              'TimbreFiscalDigital',
              namespaceUri: 'http://www.sat.gob.mx/TimbreFiscalDigital',
            )
            .single;
        final signed =
            stamp.getAttribute('selloCFD') ?? stamp.getAttribute('SelloCFD');
        final diffs = item.compare(parsed);
        if (signed != null && signed != root.getAttribute('Sello')) {
          if (diffs.length != 1 || diffs.single != 'sello del timbre') {
            throw StateError('Falta advertencia');
          }
          mismatches++;
        } else if (diffs.isNotEmpty) {
          throw StateError('Diferencias');
        }
        images++;
      } catch (e) {
        failures++;
        stdout.writeln(
          'Revisar ${file.uri.pathSegments.last} · ${e.runtimeType}',
        );
      }
    }
  }
  stdout.writeln(
    'Retenciones $counts · $images QR · $mismatches sellos discordantes · $partial sin sello · $failures errores',
  );
  if (images < 25 || partial < 4 || mismatches < 2 || failures > 0) {
    exitCode = 1;
  }
}
