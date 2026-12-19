import 'dart:io';

import 'package:sat_certifica/features/public_data/domain/download_response.dart';

void main() {
  const path = '../ejemplos/Skills_MX/mcp-servers/mp_sat_ws/tests/fixtures';
  DownloadResponse load(String name) =>
      readDownloadResponse(File('$path/$name.xml').readAsBytesSync());
  final request = load('solicitud-emitidos');
  final denied = load('verificacion-0-paquetes');
  final ready = load('verificacion-2-paquetes');
  final delivery = load('descarga-paquete');
  if (!request.summary.contains('d49af78d-1c80-4221-a48d-345ace91626b') ||
      !denied.summary.startsWith('Rechazada · Código 5004') ||
      denied.ids.isNotEmpty ||
      !ready.summary.contains('12345 comprobantes') ||
      ready.ids.length != 2 ||
      !ready.ids.last.endsWith('_02') ||
      delivery.index?.xml.length != 1) {
    throw StateError('Diferencias con los ejemplos de descarga');
  }
  stdout.writeln('OK 4 respuestas, dos identificadores y un XML conciliable.');
}
