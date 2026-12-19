import 'dart:io';

import 'package:sat_certifica/features/public_data/data/certificate_repository.dart';

import 'package:sat_certifica/features/public_data/data/resources.dart';
import 'package:sat_certifica/features/public_data/domain/lists.dart';

Future<void> main() async {
  final cert = await fetchCertificate('00001000000504465028');
  stdout.writeln(
    'Certificado público con serie comprobada · ${cert.raw.length} bytes',
  );
  for (final item in SatResource.values) {
    try {
      final data = await const PublicFiles().download(item);
      if (item.isList) {
        final index = indexPublication(data);
        stdout.writeln(
          '${item.name} · ${index.entries.length} RFC · ${index.skipped} omitidas',
        );
      } else {
        stdout.writeln('${item.name} · ${data.length} bytes');
      }
    } catch (e) {
      stderr.writeln(
        '${item.name} · ${e is FormatException ? e.message : "Error de descarga"}',
      );
      exitCode = 1;
    }
  }
}
