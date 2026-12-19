import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../cfdi/data/invoice_xml.dart';
import '../../cfdi/data/withholding.dart';
import 'retention_figures.dart';

const maxPackageBytes = 32 * 1024 * 1024;
const maxExpandedBytes = 64 * 1024 * 1024;
const maxEntries = 10000;
final _uuid = RegExp(r'^[0-9A-F]{8}-(?:[0-9A-F]{4}-){3}[0-9A-F]{12}$');
final _rfc = RegExp(r'^[A-ZÑ&]{3,4}\d{6}[0-9A-Z]{3}$');

class PackageRow {
  final String uuid, issuer, receiver, total, kind;
  final String? state;
  final BigInt units;
  final BigInt? held;
  final RetentionDetail? detail;
  bool get retention => detail != null || held != null;
  final String period, currency, documentType;
  PackageRow(
    String folio,
    String from,
    String to,
    this.total,
    this.kind, {
    this.state,
    this.held,
    this.detail,
    this.period = '',
    this.currency = '',
    this.documentType = '',
  }) : units = packageUnits(total),
       uuid = folio.toUpperCase(),
       issuer = from.toUpperCase(),
       receiver = to.toUpperCase() {
    if (!_uuid.hasMatch(uuid) ||
        !_rfc.hasMatch(issuer) ||
        !(_rfc.hasMatch(receiver) || (receiver.isEmpty && retention))) {
      throw const FormatException(
        'El paquete contiene un UUID, RFC o importe inválido.',
      );
    }
  }

  bool matches(PackageRow other) =>
      retention == other.retention &&
      held == other.held &&
      issuer == other.issuer &&
      receiver == other.receiver &&
      units == other.units;
}

class PackageIndex {
  final Map<String, PackageRow> xml = {}, metadata = {};
  final Set<String> conflicts = {};
  int duplicates = 0;
  int get length => xml.length + metadata.length;
  void add(PackageRow item) {
    final target = item.state == null ? xml : metadata;
    final old = target[item.uuid];
    if (old != null) {
      duplicates++;
      if (!old.matches(item) ||
          old.detail != item.detail ||
          old.state != item.state ||
          old.period != item.period ||
          old.currency != item.currency ||
          old.documentType != item.documentType ||
          old.kind != item.kind) {
        conflicts.add(item.uuid);
      }
      return;
    }
    if (length >= 100000) {
      throw const FormatException('Hasta 100,000 registros por sesión.');
    }
    target[item.uuid] = item;
  }

  void merge(PackageIndex other) {
    if (length + other.length > 100000) {
      throw const FormatException('Hasta 100,000 registros por sesión.');
    }
    other.xml.values.forEach(add);
    other.metadata.values.forEach(add);
    conflicts.addAll(other.conflicts);
    duplicates += other.duplicates;
  }

  Iterable<String> get ids => {...xml.keys, ...metadata.keys};
  String outcome(String uuid) {
    final a = xml[uuid], b = metadata[uuid];
    if (conflicts.contains(uuid)) return 'Duplicado con diferencias';
    if (a == null) return 'Solo metadatos';
    if (b == null) return 'Solo XML';
    if (!a.matches(b)) return 'Revisar datos';
    if (a.retention && a.receiver.isEmpty) return 'Sin RFC para comparar';
    return 'Coincide';
  }

  String differences(String uuid) {
    final a = xml[uuid], b = metadata[uuid];
    if (a == null || b == null || conflicts.contains(uuid)) return '';
    return [
      if (a.retention != b.retention) 'Tipo de comprobante',
      if (a.issuer != b.issuer) 'RFC emisor',
      if (a.receiver != b.receiver || a.receiver.isEmpty) 'RFC receptor',
      if (a.units != b.units) 'Importe de operación',
      if (a.retention && b.retention && a.held != b.held) 'Monto retenido',
    ].join(', ');
  }

  String report() {
    final lines = [
      'UUID|Origen|RFC emisor|RFC receptor|Importe|Estado en metadatos|Comparación|Monto retenido|Campos por revisar',
    ];
    for (final id in ids) {
      final a = xml[id], b = metadata[id];
      for (final item in [?a, ?b]) {
        lines.add(
          [
            id,
            item.kind,
            item.issuer,
            item.receiver,
            item.total,
            item.state ?? (outcome(id) == 'Coincide' ? b?.state : null) ?? '',
            outcome(id),
            if (item.held case final amount?) packageMoney(amount) else '',
            differences(id),
          ].join('|'),
        );
      }
    }
    return lines.join('\r\n');
  }
}

void _metadata(Uint8List bytes, PackageIndex target) {
  final lines = const LineSplitter()
      .convert(utf8.decode(bytes))
      .where((v) => v.trim().isNotEmpty);
  if (lines.isEmpty) throw const FormatException('Archivo de metadatos vacío.');
  final names = lines.first
      .toLowerCase()
      .split('~')
      .map((e) => e.trim())
      .toList();
  final retention = names.contains('montoop') || names.contains('montoret');
  final cols = [
    'uuid',
    'rfcemisor',
    'rfcreceptor',
    retention ? 'montoop' : 'monto',
    'estatus',
    if (retention) 'montoret',
  ].map(names.indexOf).toList();
  if (cols.contains(-1) ||
      names.toSet().length != names.length ||
      names.contains('') ||
      retention && names.contains('monto')) {
    throw const FormatException(
      'Usa columnas separadas por ~ con UUID, RFC, estatus y Monto para CFDI o MontoOp y MontoRet para retenciones.',
    );
  }
  for (final line in lines.skip(1)) {
    final fields = line.split('~');
    if (fields.length != names.length) {
      throw const FormatException('Registro de metadatos incompleto.');
    }
    String field(int i) => fields[cols[i]].trim();
    final state = switch (field(4).toLowerCase()) {
      '1' || 'vigente' => 'Vigente',
      '0' || 'cancelado' => 'Cancelado',
      _ => throw const FormatException('Estatus de metadatos desconocido.'),
    };
    target.add(
      PackageRow(
        field(0),
        field(1),
        field(2),
        field(3),
        retention ? 'Metadatos de retención' : 'Metadatos',
        held: retention ? packageUnits(field(5)) : null,
        state: state,
      ),
    );
  }
}

PackageRow _xml(Uint8List bytes) {
  final source = utf8.decode(bytes);
  if (source.contains('<!DOCTYPE') || source.contains('<!ENTITY')) {
    throw const FormatException('XML con declaración no admitida.');
  }
  final root = XmlDocument.parse(source).rootElement;
  if (root.name.local == 'Comprobante') {
    final data = readInvoice(bytes);
    final date = root.getAttribute('Fecha') ?? '';
    final validDate =
        date.length >= 10 &&
        DateTime.tryParse(date.substring(0, 10))
                ?.toIso8601String()
                .substring(0, 10) ==
            date.substring(0, 10);
    final currency = root.getAttribute('Moneda') ?? '';
    final type = root.getAttribute('TipoDeComprobante') ?? '';
    return PackageRow(
      data.uuid,
      data.issuer,
      data.recipient,
      data.total,
      'CFDI',
      period: validDate ? date.substring(0, 7) : '',
      currency: RegExp(r'^[A-Z]{3}$').hasMatch(currency) ? currency : '',
      documentType: {'I', 'E', 'P', 'T', 'N'}.contains(type) ? type : '',
    );
  }
  final data = withholdingFromRoot(root);
  if (data.differentStamp) {
    throw const FormatException(
      'La retención tiene sellos distintos en el timbre y en el comprobante.',
    );
  }
  final figures = retentionFigures(root, data.foreignId);
  return PackageRow(
    data.uuid,
    data.issuer,
    data.recipient ?? '',
    data.total,
    'Retención',
    held: figures.held,
    detail: figures.detail,
  );
}

class _BoundedOutput extends OutputMemoryStream {
  final int limit;
  _BoundedOutput(this.limit);
  void check(int extra) {
    if (extra < 0 || extra + length > limit) {
      throw const FormatException('Se excedió el tamaño declarado del ZIP.');
    }
  }

  @override
  void writeByte(int value) {
    check(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    check(stream.length);
    super.writeStream(stream);
  }
}

PackageIndex readPackage(
  (String, Uint8List) input, {
  void Function(Uint8List)? onInvoice,
}) {
  final (fileName, bytes) = input;
  final index = PackageIndex();
  if (bytes.isEmpty || bytes.length > maxPackageBytes) {
    throw const FormatException(
      'Selecciona un archivo con contenido de hasta 32 MB.',
    );
  }
  void read(String name, Uint8List contents) {
    if (name.toLowerCase().endsWith('.xml')) {
      if (contents.length > maxInvoiceBytes) {
        throw const FormatException('XML mayor de 5 MB.');
      }
      index.add(_xml(contents));
      onInvoice?.call(contents);
    } else if (name.toLowerCase().endsWith('.txt')) {
      if (onInvoice != null) {
        throw const FormatException(
          'Para DIOT selecciona solo XML o un ZIP de XML.',
        );
      }
      _metadata(contents, index);
    } else {
      throw const FormatException(
        'Se admiten únicamente XML y TXT de metadatos dentro del ZIP.',
      );
    }
  }

  try {
    if (fileName.toLowerCase().endsWith('.zip')) {
      final decoder = ZipDecoder();
      final archive = decoder.decodeBytes(bytes);
      if (archive.length > maxEntries ||
          archive.length != decoder.directory.fileHeaders.length) {
        throw const FormatException(
          'Demasiadas entradas o nombres repetidos en el ZIP.',
        );
      }
      int total = 0;
      for (final file in archive) {
        if (file.isSymbolicLink ||
            file.name.contains('\\') ||
            file.name.startsWith('/') ||
            file.name.split('/').contains('..')) {
          throw const FormatException('Ruta no permitida en el ZIP.');
        }
        if (file.isDirectory) continue;
        total += file.size;
        final limit = file.name.toLowerCase().endsWith('.xml')
            ? maxInvoiceBytes
            : maxPackageBytes;
        if (total > maxExpandedBytes || file.size < 1 || file.size > limit) {
          throw const FormatException(
            'Paquete vacío o demasiado grande al descomprimirse.',
          );
        }
        final out = _BoundedOutput(file.size);
        file.writeContent(out);
        final data = out.getBytes();
        if (data.length != file.size || getCrc32(data) != file.crc32) {
          throw const FormatException('El ZIP tiene un archivo dañado.');
        }
        read(file.name, data);
      }
    } else {
      read(fileName, bytes);
    }
    if (index.length == 0) {
      throw const FormatException('No hay registros en el paquete.');
    }
    return index;
  } on FormatException catch (e) {
    if (e.source != null) {
      throw const FormatException('Datos inválidos en el paquete.');
    }
    rethrow;
  } catch (_) {
    throw const FormatException(
      'No se pudo leer el paquete completo. Revisa el formato y los timbres.',
    );
  }
}
