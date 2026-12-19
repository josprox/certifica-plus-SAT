import 'package:xml/xml.dart';

// ConsultaAcusesServiceWS?xsd=1. The two operations share the same result.
// Do not infer the original request or expose acuseDocumento in a text report.
({String label, List<String> fields, bool error}) parseAcknowledgment(
  XmlElement result,
) {
  const xsi = 'http://www.w3.org/2001/XMLSchema-instance';
  Never invalid() => throw const FormatException(
    'Revisa la estructura de la respuesta de acuses de VUCEM.',
  );
  bool nil(XmlElement e) {
    final v = e.getAttribute('nil', namespaceUri: xsi)?.trim();
    if (v == null || v == 'false' || v == '0') return false;
    if (v != 'true' && v != '1' ||
        e.childElements.isNotEmpty ||
        e.innerText.isNotEmpty) {
      invalid();
    }
    return true;
  }

  if (nil(result)) {
    return (
      label: 'Consulta de acuses sin resultado',
      fields: <String>[],
      error: true,
    );
  }
  final fields = <String>[];
  String plain(XmlElement e) {
    if (e.childElements.isNotEmpty || nil(e)) invalid();
    return e.innerText.trim();
  }

  void add(String name, String value) {
    if (fields.length >= 10000) invalid();
    if (value.isNotEmpty) {
      fields.add(
        '$name · ${value.length > 512 ? "[contenido largo omitido]" : value.replaceAll(RegExp(r"\s+"), " ")}',
      );
    }
  }

  void sequence(
    XmlElement parent,
    List<String> order,
    Set<String> repeat,
    void Function(XmlElement, String) consume,
  ) {
    int last = -1;
    for (final node in parent.children) {
      if (node is XmlComment) continue;
      if (node is! XmlElement) {
        if (node is XmlText && node.value.trim().isEmpty) continue;
        invalid();
      }
      final name = node.name.local;
      final i = order.indexOf(name);
      if ((node.name.namespaceUri ?? '').isNotEmpty ||
          i < 0 ||
          i < last ||
          i == last && !repeat.contains(name)) {
        invalid();
      }
      last = i;
      consume(node, name);
    }
  }

  bool? failed;
  int? code;
  bool document = false;
  bool hasErrors = false;
  int count = 0;
  sequence(
    result,
    const [
      'code',
      'descripcion',
      'error',
      'mensaje',
      'mensajeErrores',
      'acuseDocumento',
    ],
    const {'mensaje', 'mensajeErrores'},
    (e, name) {
      if (++count > 10000) invalid();
      switch (name) {
        case 'code':
          final raw = plain(e);
          if (!RegExp(r'^[+-]?[0-9]+$').hasMatch(raw)) invalid();
          final n = int.tryParse(raw);
          if (n == null || n < -2147483648 || n > 2147483647) invalid();
          code = n;
        case 'error':
          failed = switch (plain(e)) {
            '1' || 'true' => true,
            '0' || 'false' => false,
            _ => invalid(),
          };
        case 'descripcion':
          add('Descripción', plain(e));
        case 'mensaje':
        case 'mensajeErrores':
          if (nil(e)) return;
          final isError = name == 'mensajeErrores';
          if (isError) hasErrors = true;
          final prefix = isError ? 'Error' : 'Mensaje';
          sequence(
            e,
            const ['claveMensaje', 'descripcion'],
            const {},
            (child, tag) => add(
              '$prefix · ${tag == "claveMensaje" ? "clave" : "descripción"}',
              plain(child),
            ),
          );
        case 'acuseDocumento':
          document = plain(e).isNotEmpty;
      }
    },
  );
  if (code == null || failed == null) invalid();
  final error = failed! || hasErrors;
  return (
    label:
        'Consulta de acuses · código $code · ${error
            ? "con errores"
            : document
            ? "documento incluido"
            : "sin documento"}',
    fields: [
      ...fields,
      if (document) 'Documento omitido del informe. Conserva el XML original.',
    ],
    error: error,
  );
}
