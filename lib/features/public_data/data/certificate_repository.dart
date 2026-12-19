import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../core/crypto/certifica.dart';

Uri certificateUri(String serial) {
  if (!RegExp(r'^[0-9]{20}$').hasMatch(serial)) {
    throw const FormatException('El número de serie debe tener 20 dígitos.');
  }
  final parts = [
    serial.substring(0, 6),
    serial.substring(6, 12),
    for (int i = 12; i < 18; i += 2) serial.substring(i, i + 2),
    '$serial.cer',
  ];
  return Uri.https('rdc.sat.gob.mx', '/rccf/${parts.join("/")}');
}

Future<PublicCertificate> fetchCertificate(
  String serial, {
  http.Client Function() factory = http.Client.new,
}) async {
  final endpoint = certificateUri(serial);
  final client = factory();
  Future<PublicCertificate> load() async {
    final response = await client.send(
      http.Request('GET', endpoint)..followRedirects = false,
    );
    if (response.statusCode != 200) {
      throw const FormatException(
        'El repositorio del SAT no entregó el certificado.',
      );
    }
    final data = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (data.length + chunk.length > 65536) {
        throw const FormatException('Tamaño de certificado inesperado.');
      }
      data.add(chunk);
    }
    final cert = PublicCertificate(data.takeBytes());
    if (cert.number != serial) {
      throw const FormatException(
        'La serie recibida no coincide con la solicitada.',
      );
    }
    return cert;
  }

  try {
    return await load().timeout(const Duration(seconds: 20));
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('No se pudo consultar el repositorio del SAT.');
  } finally {
    client.close();
  }
}
