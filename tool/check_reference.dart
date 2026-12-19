import 'dart:io';

import 'package:sat_certifica/core/crypto/certifica.dart';

import 'package:sat_certifica/core/crypto/verify.dart';
import 'package:sat_certifica/features/public_data/domain/lists.dart';

Future<void> main() async {
  final root = Directory.fromUri(
    Platform.script.resolve('../../python-satcfdi/tests/'),
  );
  const serial = '00001000000504465028';
  final certificate = PublicCertificate(
    await File.fromUri(root.uri.resolve('pac_sat_responses/$serial.cer'))
        .readAsBytes(),
  );
  if (certificate.number != serial) {
    throw StateError('La serie del certificado de referencia cambió.');
  }
  final count = <String, int>{};
  for (final folder in ['test_certifica', 'pac_sat_responses/listado_69']) {
    final dir = Directory.fromUri(root.uri.resolve('$folder/'));
    await for (final file in dir.list(recursive: true, followLinks: false)) {
      if (file is! File) continue;
      final ext = file.path.split('.').last.toLowerCase();
      if (!{'req', 'ren', 'sdg', 'csv'}.contains(ext)) continue;
      try {
        final bytes = await file.readAsBytes();
        switch (ext) {
          case 'req':
            verifyRequest(bytes);
          case 'ren':
            inspectRenewal(bytes);
          case 'sdg':
            inspectSeals(bytes);
          case 'csv':
            indexPublication(bytes);
        }
        count[ext] = (count[ext] ?? 0) + 1;
      } catch (e, stack) {
        stderr.writeln(
          'Revisar $ext en ${file.parent.uri.pathSegments.reversed.skip(1).first} · ${e.runtimeType} · ${stack.toString().split("\n").take(3).join(" ")}',
        );
        exitCode = 1;
      }
    }
  }
  final special = File.fromUri(
    root.uri.resolve('pac_sat_responses/listado_69b.txt'),
  );
  indexPublication(await special.readAsBytes());
  count['69-B'] = 1;
  const requiredCases = {'req': 6, 'ren': 2, 'sdg': 2, 'csv': 5, '69-B': 1};
  for (final entry in requiredCases.entries) {
    if ((count[entry.key] ?? 0) < entry.value) exitCode = 1;
  }
  stdout.writeln('Casos compatibles · $count');
}
