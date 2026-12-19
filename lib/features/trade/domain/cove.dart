import 'package:xml/xml.dart';

import 'cove_layout.dart';

Never _reject(String field) => throw FormatException(
  'E-Document · revisa el campo $field y el orden del XML.',
);

final _decimal = RegExp(r'^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)$');
final _date = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})(?:Z|[+-](?:0\d|1[0-3]):[0-5]\d|[+-]14:00)?$',
);
bool _validDate(String s) {
  final m = _date.firstMatch(s);
  if (m == null) return false;
  final y = int.parse(m[1]!), month = int.parse(m[2]!), day = int.parse(m[3]!);
  final d = DateTime.utc(y, month, day);
  return y > 0 && d.year == y && d.month == month && d.day == day;
}

class _Sum {
  BigInt units = BigInt.zero;
  int scale = 0;
  void add(String value) {
    final pieces = value.split('.');
    final places = pieces.length == 1 ? 0 : pieces.last.length;
    if (places > scale) {
      units *= BigInt.from(10).pow(places - scale);
      scale = places;
    }
    units += BigInt.parse(pieces.join()) * BigInt.from(10).pow(scale - places);
  }

  @override
  String toString() {
    final s = units.abs().toString().padLeft(scale + 1, '0');
    final split = s.length - scale;
    return '${units.isNegative ? "-" : ""}${s.substring(0, split)}${scale == 0 ? "" : ".${s.substring(split)}"}';
  }
}

({String label, List<String> fields, bool error}) readCove(XmlElement root) {
  if (root.name.namespaceUri != coveNamespace ||
      root.name.local != 'ConsultarEdocumentResponse') {
    _reject('ConsultarEdocumentResponse');
  }
  var remaining = 50000;
  void check(XmlElement node, String type) {
    if (--remaining < 0) {
      throw const FormatException('E-Document supera 50,000 elementos.');
    }
    final layout = coveLayout[type];
    final name = node.name.local;
    if (node.attributes.any(
      (a) => a.name.local == 'nil' && {'1', 'true'}.contains(a.value.trim()),
    )) {
      _reject(name);
    }
    if (layout == null) {
      if (node.childElements.isNotEmpty) _reject(name);
      final s = node.innerText.trim();
      switch (type) {
        case 'int':
          final n = int.tryParse(s, radix: 10);
          if (n == null || n < -2147483648 || n > 2147483647) _reject(name);
        case 'decimal':
          if (s.length > 100 || !_decimal.hasMatch(s)) _reject(name);
        case 'boolean':
          if (!{'true', 'false', '1', '0'}.contains(s)) _reject(name);
        case 'date':
          if (!_validDate(s)) _reject(name);
        case 'string':
          break;
        default:
          _reject(name);
      }
      return;
    }
    if (node.children.any(
      (n) =>
          n is! XmlElement && n is! XmlComment && n.innerText.trim().isNotEmpty,
    )) {
      _reject(name);
    }
    final it = node.childElements.iterator;
    var more = it.moveNext();
    for (final (key, childType, min, repeat) in layout) {
      int count = 0;
      while (more &&
          it.current.name.local == key &&
          it.current.name.namespaceUri == coveNamespace) {
        check(it.current, childType);
        count++;
        more = it.moveNext();
        if (!repeat) break;
      }
      if (count < min) _reject(key);
    }
    if (more) _reject(name);
  }

  check(root, 'Root');
  XmlElement child(XmlElement e, String name) =>
      e.getElement(name, namespaceUri: coveNamespace)!;
  String value(XmlElement e, String name) => child(e, name).innerText.trim();
  String safe(String v) => v.length > 512
      ? '[texto largo omitido]'
      : v.replaceAll(RegExp(r'\s+'), ' ');
  final response = child(root, 'response');
  final errors = child(response, 'errores').childElements;
  final failed =
      {'true', '1'}.contains(value(response, 'contieneError')) ||
      errors.isNotEmpty;
  final fields = <String>[
    if (value(response, 'mensaje').isNotEmpty)
      'Mensaje · ${safe(value(response, "mensaje"))}',
    for (final e in errors.take(20)) 'Error · ${safe(e.innerText)}',
    if (errors.length > 20) 'Se muestran 20 de ${errors.length} errores.',
  ];
  if (failed) {
    return (label: 'E-Document con errores', fields: fields, error: true);
  }
  final result = child(response, 'resultadoBusqueda');
  for (final entry in result.childElements) {
    final label = entry.name.local == 'cove'
        ? 'COVE'
        : 'Adenda ${safe(value(entry, "numeroAdenda"))}';
    final invoices = child(entry, 'facturas').childElements;
    final sums = <String, _Sum>{};
    int goods = 0;
    for (final invoice in invoices) {
      for (final item in child(invoice, 'mercancias').childElements) {
        goods++;
        final currency = value(item, 'tipoMoneda');
        if (currency.isEmpty ||
            currency.length > 30 ||
            currency.contains(RegExp(r'\s'))) {
          _reject('tipoMoneda');
        }
        (sums[currency] ??= _Sum()).add(value(item, 'valorTotal'));
      }
    }
    fields.add(
      '$label · ${safe(value(entry, "eDocument"))} · ${value(entry, "fechaExpedicion")}',
    );
    fields.add('Facturas · ${invoices.length} · Mercancías · $goods');
    for (final total in sums.entries) {
      fields.add('$label · ${total.key} · ${total.value}');
    }
  }
  return (
    label: 'E-Document · importes separados por moneda',
    fields: fields,
    error: false,
  );
}
