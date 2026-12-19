import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../cfdi/domain/environment.dart';

enum DownloadStage { ready, requested, processing, available, saved }

class DownloadDemo {
  DownloadStage stage = DownloadStage.ready;
  bool withholding = false;
  void advance() {
    stage = switch (stage) {
      DownloadStage.ready => DownloadStage.requested,
      DownloadStage.requested => DownloadStage.processing,
      DownloadStage.processing => DownloadStage.available,
      _ => throw StateError('La solicitud ya terminó.'),
    };
  }

  Uint8List exampleMetadata() {
    final lines = [
      withholding
          ? 'Uuid~RfcEmisor~RfcReceptor~MontoOp~MontoRet~Estatus'
          : 'Uuid~RfcEmisor~RfcReceptor~Monto~Estatus',
    ];
    for (final item in SandboxExample.values) {
      final data = item.invoice;
      lines.add(
        [
          data.uuid,
          data.issuer,
          data.recipient,
          data.total,
          if (withholding) '1.00',
          item == SandboxExample.current ? '1' : '0',
        ].join('~'),
      );
    }
    return utf8.encode(lines.join('\r\n'));
  }

  Uint8List verification() => utf8.encode(
    '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" xmlns="http://DescargaMasivaTerceros.sat.gob.mx"><s:Body><VerificaSolicitudDescargaResponse><VerificaSolicitudDescargaResult CodEstatus="5000" EstadoSolicitud="3" NumeroCFDIs="2"><IdsPaquetes>DEMO_01</IdsPaquetes><IdsPaquetes>DEMO_02</IdsPaquetes></VerificaSolicitudDescargaResult></VerificaSolicitudDescargaResponse></s:Body></s:Envelope>',
  );

  Uint8List buildZip({int? part}) {
    if (stage != DownloadStage.available) {
      throw StateError('Paquete no disponible.');
    }
    final archive = Archive();
    for (final (i, example) in SandboxExample.values.indexed) {
      if (part != null && i != part) continue;
      final data = example.invoice;
      final stamp =
          '<t:TimbreFiscalDigital xmlns:t="http://www.sat.gob.mx/TimbreFiscalDigital" UUID="${data.uuid}"/>';
      final xml = withholding
          ? '<r:Retenciones xmlns:r="http://www.sat.gob.mx/esquemas/retencionpago/2" Version="2.0" CveRetenc="01"><r:Emisor RfcE="${data.issuer}"/><r:Receptor><r:Nacional RfcR="${data.recipient}"/></r:Receptor><r:Periodo Ejercicio="2025" MesIni="01" MesFin="02"/><r:Totales MontoTotOperacion="${data.total}" MontoTotGrav="${data.total}" MontoTotExent="0" MontoTotRet="1.00"/><r:Complemento>$stamp</r:Complemento></r:Retenciones>'
          : '<c:Comprobante xmlns:c="http://www.sat.gob.mx/cfd/4" Version="4.0" Fecha="2025-02-01T10:00:00" Moneda="MXN" TipoDeComprobante="I" Total="${data.total}" Sello="AAAA${data.sealEnd}"><c:Emisor Rfc="${data.issuer}"/><c:Receptor Rfc="${data.recipient}"/><c:Complemento>$stamp</c:Complemento></c:Comprobante>';
      archive.addFile(
        ArchiveFile.bytes(
          'DEMO-${example.name}.xml',
          utf8.encode(
            '<!-- SIMULACIÓN LOCAL SIN VALIDEZ FISCAL. XML PARCIAL. -->$xml',
          ),
        ),
      );
    }
    return ZipEncoder().encodeBytes(archive);
  }
}
