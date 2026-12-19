import 'dart:typed_data';

import 'download_response.dart';
import 'packages.dart';

PackageIndex readDelivery((String, Uint8List) input) {
  final name = input.$1.toLowerCase();
  if (name.endsWith('.zip')) return readPackage(input);
  if (name.endsWith('.xml')) {
    final response = readDownloadResponse(input.$2);
    if (response.index != null) return response.index!;
  }
  throw const FormatException(
    'Selecciona el ZIP o la respuesta SOAP de entrega con el paquete incluido.',
  );
}

/// IDs are assigned explicitly by the operator. The service's ZIP payload
/// alone does not prove its request ID or the authenticity of its contents.
class DownloadBatch {
  DownloadBatch(DownloadResponse verification)
    : ids = List.unmodifiable(verification.ids),
      expected = verification.expected ?? 0 {
    if (expected < 1 || ids.isEmpty) {
      throw const FormatException(
        'Se requiere una verificación terminada con identificadores de paquete.',
      );
    }
    if (expected > 100000) {
      throw const FormatException(
        'La verificación supera los 100,000 registros que se pueden revisar juntos.',
      );
    }
  }
  final List<String> ids;
  final int expected;
  final _parts = <String, PackageIndex>{};
  final _uuids = <String>{};
  int get received => _parts.length;
  int get count => _uuids.length;
  bool get complete => received == ids.length && count == expected;
  int? size(String id) => _parts[id]?.length;
  String get status => complete
      ? 'Recuento local coincidente'
      : received == ids.length
      ? 'El número de UUID no coincide'
      : ids.length - received == 1
      ? 'Falta un paquete'
      : 'Faltan ${ids.length - received} paquetes';

  void add(String id, String filename, PackageIndex part) {
    if (!ids.contains(id) || _parts.containsKey(id)) {
      throw const FormatException(
        'El paquete ya se agregó o no pertenece a la lista.',
      );
    }
    final stem = filename.replaceFirst(RegExp(r'\.[^.]+$'), '').toUpperCase();
    if (stem != id.toUpperCase() &&
        ids.any((key) => key.toUpperCase() == stem)) {
      throw const FormatException(
        'El nombre corresponde a otro identificador de esta lista.',
      );
    }
    if (part.length == 0 ||
        part.duplicates != 0 ||
        part.conflicts.isNotEmpty ||
        part.ids.any(_uuids.contains)) {
      throw const FormatException(
        'El paquete está vacío o contiene UUID repetidos en esta verificación.',
      );
    }
    if (count + part.length > 100000) {
      throw const FormatException('Hasta 100,000 registros por revisión.');
    }
    if (part.metadata.isNotEmpty && part.xml.isNotEmpty) {
      throw const FormatException(
        'No mezcles XML y metadatos en una misma entrega.',
      );
    }
    final records = part.xml.isNotEmpty ? part.xml : part.metadata;
    final first = records.values.first;
    if (records.values.any((r) => r.retention != first.retention)) {
      throw const FormatException('El paquete mezcla CFDI y retenciones.');
    }
    if (_parts.isNotEmpty) {
      final other = _parts.values.first;
      final sample =
          (other.xml.isNotEmpty ? other.xml : other.metadata).values.first;
      if (other.xml.isEmpty != part.xml.isEmpty ||
          first.retention != sample.retention) {
        throw const FormatException(
          'Usa el mismo tipo de comprobante y de archivo en todos los paquetes.',
        );
      }
    }
    _parts[id] = part;
    _uuids.addAll(records.keys);
  }

  void remove(String id) {
    final old = _parts.remove(id);
    if (old != null) _uuids.removeAll(old.ids);
  }

  void mergeInto(PackageIndex target) {
    if (!complete) {
      throw const FormatException(
        'Completa la lista y revisa el número de UUID antes de conciliar.',
      );
    }
    if (target.length + count > 100000) {
      throw const FormatException('Hasta 100,000 registros por sesión.');
    }
    for (final id in ids) {
      target.merge(_parts[id]!);
    }
  }

  String report() => [
    'Control local de paquetes · asociación manual sin autenticación',
    status,
    'UUID únicos|$count|Esperados|$expected',
    'Identificador|Estado local|Registros',
    for (final id in ids)
      '$id|${size(id) == null ? "Pendiente" : "Asociado"}|${size(id) ?? ""}',
  ].join('\r\n');
}
