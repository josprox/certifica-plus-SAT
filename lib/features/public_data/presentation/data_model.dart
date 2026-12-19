import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/crypto/certifica.dart';
import '../../../shared/task_model.dart';
import '../../certifica/data/files.dart' as files;
import '../domain/lists.dart';
import '../domain/batch.dart';
import '../domain/sua.dart';
import '../domain/diot_xml.dart';
import '../domain/simulation.dart';
import '../domain/download_response.dart';
import '../domain/download_batch.dart';
import '../domain/packages.dart';
import '../domain/worksheets.dart';
import '../data/resources.dart';
import '../data/certificate_repository.dart';

enum DataTool {
  lists('Listados SAT'),
  audit('Revisar XML'),
  draft('Crear XML'),
  cancellation('Cancelación'),
  resources('Esquemas'),
  rfc('RFC masivo'),
  csf('Constancia'),
  diot('DIOT'),
  sua('SUA'),
  trade('VUCEM'),
  certificates('Certificados'),
  download('Descarga masiva');

  const DataTool(this.label);
  final String label;
}

Uint8List _packageReport(PackageIndex index) => utf8.encode(index.report());

String _batch((String, bool, bool) data) =>
    prepareBatch(data.$1, diot: data.$2, domestic: data.$3);

(Map<String, String>, String?, int) _matches((Uint8List, Set<String>) args) {
  final index = indexPublication(args.$1);
  return (
    {
      for (final code in args.$2)
        if (index.entries.containsKey(code))
          code: index.entries[code]!.join(', '),
    },
    index.date,
    index.skipped,
  );
}

class DataModel extends TaskModel {
  DataModel(this.sandbox, {this.filesClient = const PublicFiles()});
  final PublicFiles filesClient;
  Timer? _refresh;
  bool get weekly => _refresh != null;
  bool _stop = false;
  String? progress;
  void cancelScan() {
    _stop = true;
    setWeekly(null);
  }

  void setWeekly(String? codes) {
    _refresh?.cancel();
    _refresh = null;
    if (codes != null && !sandbox && !kIsWeb) {
      _refresh = Timer.periodic(const Duration(days: 7), (_) {
        if (active && !busy && tool == DataTool.lists) scan(codes);
      });
    }
    update();
  }

  @override
  void dispose() {
    _stop = true;
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> scan(String text) => perform(() async {
    final codes = PublicationIndex.codesFor(text);
    final resources = SatResource.values.where((s) => s.isList).toList();
    _stop = false;
    output = null;
    final found = <String, List<String>>{};
    final reports = <String>[];
    int failures = 0;
    try {
      for (final (i, item) in resources.indexed) {
        if (_stop || !active) return;
        progress = 'Listado ${i + 1} de ${resources.length} · ${item.label}';
        update();
        try {
          final bytes = sandbox
              ? utf8.encode('RFC,Nombre,Supuesto\nAAA010101AAA,Demo,Simulación')
              : await filesClient.download(item);
          if (_stop || !active) return;
          final hits = await compute(_matches, (bytes, codes));
          for (final entry in hits.$1.entries) {
            (found[entry.key] ??= []).add('${item.label} · ${entry.value}');
          }
          reports.add(
            '${item.label} · ${hits.$2 ?? "sin fecha"} · ${hits.$3} omisiones',
          );
        } catch (_) {
          failures++;
          reports.add('${item.label} · no disponible');
        }
      }
      if (_stop || !active) return;
      output = [
        '${sandbox ? "Simulación" : "Cruce local"} · ${DateTime.now().toIso8601String().substring(0, 16)} · ${resources.length - failures}/${resources.length} listados',
        if (failures > 0)
          'Resultado incompleto. Revisa las fuentes al final del informe.',
        for (final code in codes)
          '$code · ${found[code]?.join(" / ") ?? "Sin coincidencias en los registros leídos"}',
        ...reports,
      ].join('\n');
    } finally {
      progress = null;
    }
  });
  final bool sandbox;
  bool domestic = false;
  SuaFile format = SuaFile.movements;
  DiotSummary? summary;
  Future<void> importDiot() => perform(() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'CFDI recibidos · XML o ZIP de XML',
    );
    if (file == null || !active) return;
    if ((await file.length() ?? 0) > maxPackageBytes) {
      throw const FormatException('El archivo supera 32 MB.');
    }
    summary = null;
    output = null;
    summary = await compute(summarizeDiot, (
      file.name,
      await file.readAsBytes(),
    ));
  });
  DataTool tool = DataTool.lists;
  SatResource source = SatResource.operations;
  PublicationIndex? index;
  String? origin;
  String? output;
  final certs = <String, PublicCertificate>{};
  DownloadDemo demo = DownloadDemo();
  PackageIndex packages = PackageIndex();
  DownloadResponse? receipt;
  DownloadBatch? batch;
  bool batchDemo = false;
  DownloadResponse? _previousReceipt;
  bool _batchRetentions = false;

  Future<void> startBatch({bool sample = false}) => perform(() async {
    if (batch != null) {
      throw const FormatException('Cierra la revisión anterior.');
    }
    if (sample && !sandbox) {
      throw const FormatException('Activa Sandbox para usar ejemplos.');
    }
    final source = sample ? readDownloadResponse(demo.verification()) : receipt;
    if (source == null) {
      throw const FormatException('Abre la verificación de la solicitud.');
    }
    batch = DownloadBatch(source);
    batchDemo = sample;
    _batchRetentions = demo.withholding;
    _previousReceipt = receipt;
    receipt = null;
  });

  Future<void> attachDelivery(String id, {(String, Uint8List)? input}) =>
      perform(() async {
        final current = batch;
        if (current == null) return;
        if (batchDemo) {
          if (!sandbox) {
            throw const FormatException('El ejemplo requiere Sandbox.');
          }
          final source = DownloadDemo()
            ..stage = DownloadStage.available
            ..withholding = _batchRetentions;
          input = ('$id.zip', source.buildZip(part: current.ids.indexOf(id)));
        } else if (input == null) {
          final file = await FilePicker.pickFile(
            dialogTitle: 'Entrega para $id · ZIP o XML SOAP',
          );
          if (file == null || !active) return;
          if ((await file.length() ?? 0) > maxPackageBytes) {
            throw const FormatException('El archivo supera 32 MB.');
          }
          input = (file.name, await file.readAsBytes());
        }
        final delivery = input!;
        final parsed = await compute(readDelivery, delivery);
        if (active && batch == current) current.add(id, delivery.$1, parsed);
      });
  void detachDelivery(String id) {
    if (busy) return;
    batch?.remove(id);
    resetOutput();
  }

  void closeBatch() {
    if (busy) return;
    batch = null;
    batchDemo = false;
    receipt = _previousReceipt;
    _previousReceipt = null;
    resetOutput();
  }

  Future<void> reconcileBatch() => perform(() async {
    final current = batch;
    if (current == null) return;
    current.mergeInto(packages);
    _previousReceipt = null;
    batch = null;
    batchDemo = false;
    receipt = DownloadResponse(
      'Recuento local coincidente · ${current.received} paquetes agregados · ${current.count} UUID',
    );
  });
  Future<void> saveBatch() => perform(() async {
    if (batch != null) {
      await files.save(
        '${sandbox ? "DEMO-" : ""}control-paquetes.txt',
        utf8.encode(batch!.report()),
      );
    }
  });
  Future<void> importResponse({Uint8List? bytes}) => perform(() async {
    if (bytes == null) {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Respuesta XML de descarga masiva',
      );
      if (file == null || !active) return;
      if ((await file.length() ?? 0) > maxPackageBytes) {
        throw const FormatException('El archivo supera 32 MB.');
      }
      bytes = await file.readAsBytes();
    }
    receipt = null;
    final parsed = await compute(readDownloadResponse, bytes!);
    if (!active) return;
    if (parsed.index case final index?) packages.merge(index);
    receipt = DownloadResponse(
      parsed.summary,
      ids: parsed.ids,
      requestId: parsed.requestId,
      expected: parsed.expected,
    );
  });
  Future<void> importPackage({bool sample = false, bool metadata = false}) =>
      perform(() async {
        final (String, Uint8List) input;
        if (sample) {
          if (!sandbox) {
            throw const FormatException('Activa Sandbox para usar ejemplos.');
          }
          input = metadata
              ? ('demo.txt', demo.exampleMetadata())
              : ('demo.zip', demo.buildZip());
        } else {
          final file = await FilePicker.pickFile(
            dialogTitle: 'Selecciona ZIP, XML o metadatos TXT',
          );
          if (file == null || !active) return;
          if ((await file.length() ?? 0) > maxPackageBytes) {
            throw const FormatException('El archivo supera 32 MB.');
          }
          input = (file.name, await file.readAsBytes());
        }
        final parsed = await compute(readPackage, input);
        if (active) packages.merge(parsed);
      });

  void clearPackages() {
    if (busy) return;
    packages = PackageIndex();
    receipt = null;
    resetOutput();
  }

  Future<void> exportWorksheet() => perform(() async {
    final report = await compute(worksheet, packages);
    if (active) {
      await files.save(
        '${sandbox ? "DEMO-" : ""}periodos.txt',
        utf8.encode(report),
      );
    }
  });
  Future<void> exportPackages() => perform(() async {
    final data = await compute(_packageReport, packages);
    if (active) {
      await files.save(
        sandbox ? 'DEMO-conciliacion.txt' : 'conciliacion.txt',
        data,
      );
    }
  });

  void resetOutput() {
    output = null;
    error = null;
    update();
  }

  void select(DataTool next) {
    if (busy) return;
    summary = null;
    tool = next;
    chooseSource(
      next == DataTool.resources ? SatResource.cfdi : SatResource.operations,
    );
  }

  void chooseSource(SatResource value) {
    if (busy) return;
    setWeekly(null);
    source = value;
    index = null;
    origin = null;
    resetOutput();
  }

  Future<void> load({bool local = false}) => perform(() async {
    setWeekly(null);
    final Uint8List data;
    final String nextOrigin;
    if (local) {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Elige el listado CSV del SAT',
      );
      if (file == null) return;
      if (!file.name.toLowerCase().endsWith('.csv') ||
          (await file.length() ?? 0) > PublicFiles.limit) {
        throw const FormatException('Elige un CSV de hasta 32 MB.');
      }
      data = await file.readAsBytes();
      if (data.length > PublicFiles.limit) {
        throw const FormatException('El archivo supera 32 MB.');
      }
      nextOrigin = 'Archivo local · ${file.name}';
    } else if (sandbox) {
      if (!source.isList) return;
      data = utf8.encode(
        'RFC,Nombre,Supuesto\nAAA010101AAA,Ejemplo,Simulación · Coincidencia',
      );
      nextOrigin = 'Ejemplo ficticio';
    } else {
      if (kIsWeb) {
        if (!await launchUrl(
          source.uri,
          mode: LaunchMode.externalApplication,
        )) {
          throw const FormatException('No se pudo abrir el recurso.');
        }
        return;
      }
      data = await const PublicFiles().download(source);
      if (!active) return;
      nextOrigin = source.label;
    }
    if (!active) return;
    if (source.isList) {
      final parsed = await compute(indexPublication, data);
      if (!active) return;
      index = parsed;
      origin = nextOrigin;
      output = null;
    } else {
      await files.save(source.filename, data);
    }
  });
  Future<void> execute(String text) => perform(() async {
    output = null;
    if (tool == DataTool.sua) {
      output = await compute(suaText, (text, format));
    } else if (tool == DataTool.lists) {
      if (index == null) {
        throw const FormatException('Carga primero un listado.');
      }
      output = index!.search(text).join('\n');
    } else {
      output = await compute(_batch, (text, tool == DataTool.diot, domestic));
    }
  });
  Future<void> export() => perform(() async {
    if (output != null) {
      await files.save(
        '${sandbox ? "DEMO-" : ""}${tool == DataTool.sua ? format.file : tool.name}.txt',
        utf8.encode(output!),
      );
    }
  });
  static final recoveryPortal = Uri.https(
    'portalsat.plataforma.sat.gob.mx',
    '/RecuperacionDeCertificados/faces/consultaCertificados.xhtml',
  );
  Future<void> openRecovery() => perform(() async {
    if (sandbox) {
      throw const FormatException(
        'La recuperación de certificados requiere Producción.',
      );
    }
    if (!await launchUrl(
      recoveryPortal,
      mode: LaunchMode.externalApplication,
    )) {
      throw const FormatException(
        'No se pudo abrir el sistema de recuperación del SAT.',
      );
    }
  });
  Future<void> retrieve(String number) => perform(() async {
    if (sandbox) {
      throw const FormatException('La descarga del SAT requiere Producción.');
    }
    if (kIsWeb) {
      if (!await launchUrl(
        certificateUri(number),
        mode: LaunchMode.externalApplication,
      )) {
        throw const FormatException('No se pudo abrir el archivo oficial.');
      }
      return;
    }
    final cert = await fetchCertificate(number);
    if (active) certs[base64Encode(cert.issuerAndSerial)] = cert;
  });
  Future<void> saveCertificate(PublicCertificate cert) => perform(() async {
    final safe = RegExp(r'^[0-9]{20}$').hasMatch(cert.number)
        ? cert.number
        : 'certificado';
    await files.save('$safe.cer', cert.raw);
  });

  Future<void> addCertificate() => perform(() async {
    final bytes = await files.choose('cer');
    if (bytes == null || !active) return;
    try {
      final cert = PublicCertificate(bytes);
      certs[base64Encode(cert.issuerAndSerial)] = cert;
    } catch (_) {
      throw const FormatException('No se pudo leer el certificado DER.');
    }
  });
  Future<void> nextDownload() => perform(() async {
    if (!sandbox) {
      throw const FormatException(
        'La simulación solo está disponible en Sandbox.',
      );
    }
    if (demo.stage == DownloadStage.saved) {
      demo = DownloadDemo();
      return;
    }
    if (demo.stage == DownloadStage.available) {
      await files.save('DEMO-sin-validez.zip', demo.buildZip());
      demo.stage = DownloadStage.saved;
    } else {
      demo.advance();
    }
  });
}
