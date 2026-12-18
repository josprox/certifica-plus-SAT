import 'package:flutter/foundation.dart';

import '../../core/crypto/certifica.dart';
import '../../core/crypto/der.dart';
import '../../core/crypto/verify.dart';
import '../../shared/task_model.dart';
import '../certifica/data/services.dart';

enum Format {
  cer('Certificado', 'Titular y vigencia'),
  req('Requerimiento', 'Firma del solicitante'),
  ren('Renovación', 'Firmas del sobre y del requerimiento'),
  sdg('Sellos digitales', 'Firma del sobre y contenido ZIP');

  const Format(this.label, this.detail);
  final String label, detail;
}

String checkFile((Format, Bytes) input) {
  final (format, data) = input;
  try {
    switch (format) {
      case Format.cer:
        final cert = Certificate(data);
        return '${cert.name} · ${cert.rfc}\n${cert.valid ? 'Dentro' : 'Fuera'} del periodo de vigencia. Vencimiento ${cert.end.toLocal().toString().split(' ').first}.';
      case Format.req:
        return 'Firma del requerimiento correcta. Titular ${verifyRequest(data)}.';
      case Format.ren:
        return inspectRenewal(data);
      case Format.sdg:
        final signed = verifyEnvelope(data);
        final payload = signed.content;
        if (payload.length < 4 ||
            payload[0] != 80 ||
            payload[1] != 75 ||
            payload[2] != 3 ||
            payload[3] != 4) {
          throw const FormatException();
        }
        return 'Firma del sobre correcta. Firmante ${signed.signer.rfc}. Se identificó una cabecera ZIP. No se comprobaron las solicitudes internas.';
    }
  } catch (_) {
    throw FormatException(
      'No se pudo comprobar el .${format.name}. Revisa que sea un archivo compatible de Certifica 4.10.',
    );
  }
}

class VerificationModel extends TaskModel {
  VerificationModel({this.services = const LocalServices()});
  final LocalServices services;
  Format? format;
  String? report;
  Future<void> select(Format next) => perform(() async {
    report = null;
    format = next;
    final data = await services.choose(next.name);
    if (data != null && active) report = await compute(checkFile, (next, data));
  });
  void clear() {
    report = null;
    error = null;
    format = null;
    update();
  }
}
