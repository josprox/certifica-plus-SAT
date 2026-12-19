import 'package:xml/xml.dart';

import 'customs_layout.dart';

Never _invalid(String name) => throw FormatException(
  'Revisa $name y el orden de los campos. El XML no coincide con la referencia incluida.',
);
final _integer = RegExp(r'^[+-]?[0-9]+$');
final _decimal = RegExp(r'^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)$');
final _date = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})(?:Z|[+-](?:0\d|1[0-3]):[0-5]\d|[+-]14:00)?$',
);
const _xsi = 'http://www.w3.org/2001/XMLSchema-instance';
bool _nil(XmlElement e) {
  final value = e.getAttribute('nil', namespaceUri: _xsi)?.trim();
  return value == '1' || value == 'true';
}

void _scalar(XmlElement node, CustomsField field) {
  final name = field.name;
  if (node.childElements.isNotEmpty) _invalid(name);
  final raw = node.innerText;
  final value = raw.trim();
  switch (field.type) {
    case 'string':
      final length =
          (field.collapse ? value.replaceAll(RegExp(r'[ \r\n\t]+'), ' ') : raw)
              .runes
              .length;
      if (field.low != null && length < int.parse(field.low!) ||
          field.high != null && length > int.parse(field.high!)) {
        _invalid(name);
      }
    case 'int':
    case 'long':
      if (value.length > 100 || !_integer.hasMatch(value)) _invalid(name);
      final n = BigInt.parse(value, radix: 10);
      if (field.low != null && n < BigInt.parse(field.low!) ||
          field.high != null && n > BigInt.parse(field.high!)) {
        _invalid(name);
      }
    case 'decimal':
      if (value.length > 100 || !_decimal.hasMatch(value)) _invalid(name);
    case 'boolean':
      if (!{'false', 'true', '0', '1'}.contains(value)) _invalid(name);
    case 'date':
      final match = _date.firstMatch(value);
      if (match == null) _invalid(name);
      final y = int.parse(match[1]!),
          m = int.parse(match[2]!),
          d = int.parse(match[3]!);
      final date = DateTime.utc(y, m, d);
      if (y == 0 || date.year != y || date.month != m || date.day != d) {
        _invalid(name);
      }
    default:
      _invalid(name);
  }
}

void _validate(XmlElement root) {
  final info = customsRoots[root.name.local];
  if (info == null || info.$1 != root.name.namespaceUri) {
    _invalid('el servicio');
  }
  int remaining = 50000;
  void check(XmlElement e, String type, CustomsField? field) {
    if (--remaining < 0) {
      throw const FormatException('La respuesta supera 50,000 elementos.');
    }
    for (final attr in e.attributes) {
      if (attr.name.prefix == 'xmlns' || attr.name.qualified == 'xmlns') {
        continue;
      }
      if (attr.name.namespaceUri != _xsi ||
          attr.name.local != 'nil' ||
          field?.nullable != true ||
          !{'true', '1', '0', 'false'}.contains(attr.value.trim())) {
        _invalid(e.name.local);
      }
    }
    if (_nil(e)) {
      if (e.innerText.isNotEmpty || e.childElements.isNotEmpty) {
        _invalid(e.name.local);
      }
      return;
    }
    final list = customsLayouts[type];
    if (list == null) {
      _scalar(e, field!);
      return;
    }
    if (e.children.any(
      (n) =>
          n is! XmlElement && n is! XmlComment && n.innerText.trim().isNotEmpty,
    )) {
      _invalid(e.name.local);
    }
    final it = e.childElements.iterator;
    var more = it.moveNext();
    for (final f in list) {
      var count = 0;
      while (more &&
          it.current.name.local == f.name &&
          (it.current.name.namespaceUri ?? '') == customsNamespaces[f.ns]) {
        check(it.current, f.type, f);
        count++;
        more = it.moveNext();
        if (!f.many) break;
      }
      if (count == 0 && !f.optional) _invalid(f.name);
    }
    if (more) _invalid(it.current.name.local);
  }

  check(root, info.$2, null);
}

// Only called after the layout has checked every namespace URI.
extension on XmlElement {
  Iterable<XmlElement> childrenNamed(String key) =>
      childElements.where((child) => child.name.local == key);
  XmlElement? childNamed(String key) => childrenNamed(key).firstOrNull;
}

String _text(XmlElement element, String name) {
  final value = element.childNamed(name)?.innerText.trim() ?? '';
  return value.length > 512
      ? '[contenido largo omitido]'
      : value.replaceAll(RegExp(r'\s+'), ' ');
}

({String label, List<String> fields, bool error}) readCustoms(XmlElement root) {
  _validate(root);
  final output = root.name.local;
  if (output.endsWith('ManifestacionResponse')) {
    final node = root.childNamed('return');
    final update = output == 'actualizarManifestacionResponse';
    final title = update
        ? 'Actualización de manifestación'
        : 'Registro de manifestación';
    if (node == null) {
      return (label: '$title sin resultado', fields: <String>[], error: true);
    }
    final messages = node.childrenNamed('mensaje').where((m) => !_nil(m));
    final result = _text(
      node,
      update ? 'mensajeActualizar' : 'numeroOperacion',
    );
    final fields = [
      if (result.isNotEmpty)
        '${update ? "Mensaje" : "Número de operación"} · $result',
      for (final m in messages.take(20))
        'Código ${_text(m, "codigoError")} · ${_text(m, "descripcionError")}',
      if (messages.length > 20)
        'Se muestran 20 de ${messages.length} mensajes.',
    ];
    final review = messages.isNotEmpty || result.isEmpty;
    return (
      label: review ? '$title · requiere revisión' : title,
      fields: fields,
      error: review,
    );
  }
  final errors = root
      .childrenNamed('error')
      .expand((e) => e.childrenNamed('mensaje'))
      .where((m) => m.innerText.trim().isNotEmpty);
  if ({'true', '1'}.contains(_text(root, 'tieneError')) || errors.isNotEmpty) {
    return (
      label: 'Respuesta de aduana con errores',
      fields: [
        for (final m in errors.take(20))
          m.innerText.length > 512
              ? '[mensaje largo omitido]'
              : m.innerText.replaceAll(RegExp(r'\s+'), ' '),
        if (errors.length > 20) 'Se muestran 20 de ${errors.length} errores.',
      ],
      error: true,
    );
  }
  if (output == 'consultarPartidaRespuesta') {
    final item = root.childNamed('partida')!;
    return (
      label: 'Partida · referencia 2013',
      fields: [
        'Número de partida · ${_text(item, "numeroPartida")}',
        'Fracción arancelaria · ${_text(item, "fraccionArancelaria")}',
        'Valor comercial · ${_text(item, "valorComercial")}',
        'Valor en aduana · ${_text(item, "valorAduana")}',
        'Valor en dólares · ${_text(item, "valorDolares")}',
      ],
      error: false,
    );
  }
  final p = root.childNamed('pedimento')!;
  final header = p.childNamed('encabezado')!;
  final parts = p.childrenNamed('partidas');
  return (
    label: 'Pedimento · referencia 2013',
    fields: [
      'Número de operación · ${_text(root, "numeroOperacion")}',
      'Pedimento · ${_text(p, "pedimento")}',
      'Valor comercial total · ${_text(header, "valorComercialTotal")}',
      'Valor aduanal total · ${_text(header, "valorAduanalTotal")}',
      'Valor en dólares · ${_text(header, "valorDolares")}',
      'Partidas · ${parts.length}',
      for (final part in parts) 'Partida · ${part.innerText.trim()}',
    ],
    error: false,
  );
}
