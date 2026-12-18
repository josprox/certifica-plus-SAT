import 'dart:io';

import 'package:sat_certifica/core/crypto/certifica.dart';
import 'package:sat_certifica/core/crypto/keys.dart';

import 'package:sat_certifica/features/certifica/domain/request.dart';
import 'package:sat_certifica/features/certifica/application/generate.dart';

void main() {
  final dir = Directory('build/ref');
  final cert = File('${dir.path}/java.cer').readAsBytesSync();
  final key = File('${dir.path}/java.key').readAsBytesSync();
  const pass = 'Prueba123!';
  for (final type in [
    FlowType.alta,
    FlowType.satId,
    FlowType.renovar,
    FlowType.moral,
    FlowType.sellos,
  ]) {
    final job = Job(
      type,
      certificate: type == FlowType.moral
          ? File('${dir.path}/moral.cer').readAsBytesSync()
          : cert,
      signer: cert,
      privateKey: key,
      current: pass,
      rfc: 'AAAA010101AA1',
      curp: 'AAAA010101HDFBBB01',
      mail: 'demo@example.org',
      password: pass,
      confirmation: pass,
      branches: [
        for (final name in ['Centro', 'Norte'])
          (name: name, password: pass, confirmation: pass),
      ],
    );
    final outputs = job.run();
    if (type == FlowType.alta) {
      final other = decryptKey(outputs.values.first, pass);
      try {
        Certificate(cert).matchKey(other);
        throw StateError("Se aceptó una llave ajena");
      } on FormatException {
        stdout.writeln("Llave ajena rechazada");
      }
    }
    for (final file in outputs.entries) {
      final ext = file.key.split('.').last;
      final name = type == FlowType.sellos && ext == 'key'
          ? file.key.split('_')[1].toUpperCase()
          : type.name;
      File('${dir.path}/$name.$ext').writeAsBytesSync(file.value);
    }
  }
}
