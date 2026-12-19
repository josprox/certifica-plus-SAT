import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'chain.dart';

class SchemaRules {
  SchemaRules(Uint8List asset)
    : data = jsonDecode(utf8.decode(GZipDecoder().decodeBytes(asset)));
  final Map data;
  final _catalogs = <String, Set<String>>{};
  final _patterns = <String, RegExp>{};
  static final _decimal = RegExp(r'^[+-]?(?:\d+(?:\.\d*)?|\.\d+)$');
  static final _integer = RegExp(r'^[+-]?\d+$');
  static final _spaces = RegExp(r'[ \r\n\t]+');
  bool supports(XmlElement e) => data['roots'].containsKey(expanded(e));
  String? _issue(String raw, dynamic type) {
    final spec =
        (type is String ? data['types'][type] ?? {'base': type} : type) as Map;
    var base = spec['base'];
    if (data['types'].containsKey(base)) {
      final inherited = _issue(raw, base);
      if (inherited != null) return inherited;
      base = data['types'][base]['base'];
    }
    final v = spec['whiteSpace'] == 'collapse' || base != 'string'
        ? raw
              .replaceAll(_spaces, ' ')
              .replaceFirst(RegExp('^ '), '')
              .replaceFirst(RegExp(r' $'), '')
        : raw;
    if (spec['values'] != null) {
      final ok = type is String
          ? _catalogs
                .putIfAbsent(type, () => Set<String>.from(spec['values']))
                .contains(v)
          : (spec['values'] as List).contains(v);
      if (!ok) return 'valor fuera del catálogo';
    }
    if (spec['pattern'] case final String pattern) {
      final re = _patterns.putIfAbsent(
        pattern,
        () => RegExp('^(?:$pattern)\$', unicode: true),
      );
      if (!re.hasMatch(v)) return 'formato incorrecto';
    }
    int length = v.runes.length;
    switch (base) {
      case 'string':
        break;
      case 'base64Binary':
        try {
          length = base64.decode(v.replaceAll(' ', '')).length;
        } on FormatException {
          return 'Base64 inválido';
        }
      case 'decimal':
      case 'integer':
      case 'short':
      case 'int':
        if (!(base == 'decimal' ? _decimal : _integer).hasMatch(v) ||
            v.length > 128) {
          return 'número inválido';
        }
        final frac = v.contains('.')
            ? v.split('.').last.replaceAll(RegExp(r'0+$'), '')
            : '';
        if (spec['fractionDigits'] != null &&
            frac.length > int.parse(spec['fractionDigits'])) {
          return 'demasiados decimales';
        }
        // Compare at a shared scale, without floating-point rounding.
        BigInt scaled(String x) {
          final parts = x.split('.');
          final fraction = parts.length > 1 ? parts.last : '';
          return BigInt.parse(parts.first + fraction.padRight(128, '0'));
        }
        final low =
            spec['minInclusive'] ??
            (base == 'int'
                ? '-2147483648'
                : base == 'short'
                ? '-32768'
                : null);
        final high =
            spec['maxInclusive'] ??
            (base == 'int'
                ? '2147483647'
                : base == 'short'
                ? '32767'
                : null);
        if ((low != null && scaled(v) < scaled(low)) ||
            (high != null && scaled(v) > scaled(high))) {
          return 'fuera del intervalo permitido';
        }
      case 'date':
      case 'dateTime':
        final date = DateTime.tryParse(v);
        if (v.length < (base == 'dateTime' ? 19 : 10) ||
            date == null ||
            !date.toIso8601String().startsWith(v.substring(0, 10)) ||
            (base == 'dateTime' &&
                (date.hour != int.tryParse(v.substring(11, 13)) ||
                    date.minute != int.tryParse(v.substring(14, 16)) ||
                    date.second != int.tryParse(v.substring(17, 19))))) {
          return 'fecha inválida';
        }
      default:
        return 'tipo sin regla local';
    }
    if ((spec['length'] != null && length != int.parse(spec['length'])) ||
        (spec['minLength'] != null && length < int.parse(spec['minLength'])) ||
        (spec['maxLength'] != null && length > int.parse(spec['maxLength']))) {
      return 'longitud incorrecta';
    }
    return null;
  }

  List<String> check(XmlElement root, {bool complements = true}) {
    final issues = <String>[];
    void add(String issue) {
      if (issues.length < 50) issues.add(issue);
    }

    void visit(XmlElement e, Map rule, String path) {
      if (issues.length >= 50) return;
      final attrs = rule['attrs'] as Map;
      for (final attr in e.attributes) {
        if (attr.name.prefix == 'xmlns' ||
            attr.name.qualified == 'xmlns' ||
            attr.name.namespaceUri ==
                'http://www.w3.org/2001/XMLSchema-instance') {
          continue;
        }
        if (!attrs.containsKey(attr.name.qualified)) {
          add('$path · atributo inesperado ${attr.name.qualified}');
        }
      }
      for (final item in attrs.entries) {
        final value = e.getAttribute(item.key);
        final spec = item.value;
        final label = '$path · ${item.key}';
        if (value == null) {
          if (spec[0]) add('$label obligatorio');
          continue;
        }
        if (spec[1] != null && spec[1] != value) {
          add('$label debe ser ${spec[1]}');
        }
        final issue = _issue(value, spec[2]);
        if (issue != null) add('$label · $issue');
      }
      if (e.children.any(
        (n) => (n is XmlText || n is XmlCDATA) && n.value!.trim().isNotEmpty,
      )) {
        add('$path · texto inesperado');
      }
      final children = e.childElements.toList();
      var pos = 0;
      bool match(Map child) =>
          pos < children.length &&
          children[pos].name.local == child['tag'] &&
          children[pos].name.namespaceUri == e.name.namespaceUri;
      void consume(Map child) {
        final tag = child['tag'];
        if (tag == 'sequence') {
          if (child['min'] == 0 &&
              !(child['nodes'] as List).cast<Map>().any(match)) {
            return;
          }
          for (final part in child['nodes']) {
            consume(part);
          }
          return;
        }
        if (tag == 'choice') {
          final selected = (child['nodes'] as List)
              .cast<Map>()
              .where(match)
              .firstOrNull;
          if (selected == null) {
            add('$path · falta una alternativa válida');
          } else {
            consume(selected);
          }
          return;
        }
        final max = int.tryParse(child['max']) ?? children.length;
        var count = 0;
        while (pos < children.length &&
            count < max &&
            (tag == 'any' || match(child)) &&
            issues.length < 50) {
          final node = children[pos++];
          count++;
          if (tag == 'any') {
            if (complements && e.name.local != 'Addenda') {
              final sub = data['roots'][expanded(node)];
              if (sub == null) {
                add('$path · sin esquema local para ${node.name.local}');
              } else if (node.name.local == 'Comprobante' ||
                  node.name.local == 'Retenciones') {
                add('$path · documento anidado');
              } else {
                visit(node, sub, '$path/${node.name.local}');
              }
            }
          } else {
            visit(node, child, '$path/$tag[$count]');
          }
        }
        if (count < child['min']) {
          add(
            '$path · falta ${tag == "any" ? "contenido" : tag} o está fuera de orden',
          );
        }
      }

      for (final part in rule['nodes']) {
        consume(part);
      }
      if (pos < children.length) {
        add('$path · ${children[pos].name.local} inesperado o fuera de orden');
      }
    }

    if (!supports(root)) return ['Sin esquema local para ${root.name.local}'];
    visit(root, data['roots'][expanded(root)], root.name.local);
    return issues;
  }
}

List<String> validateSchema((Uint8List, Uint8List) input) =>
    SchemaRules(input.$2).check(readFiscalXml(input.$1));
