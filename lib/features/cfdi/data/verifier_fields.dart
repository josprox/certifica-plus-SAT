Map<String, String> verifierFields(
  String text,
  RegExp link,
  Set<String> allowed,
) {
  if (text.length > 512 ||
      text.contains('#') ||
      text.contains('?') && text.indexOf('?') != text.lastIndexOf('?')) {
    throw const FormatException("QR inválido");
  }
  final header = link.firstMatch(text);
  if (header == null) {
    throw const FormatException("QR inválido");
  }
  // RFCs can contain literal ampersands. A literal + in the seal is not a space.
  final query = text.substring(header.end);
  final fields = <String, String>{};
  for (final pair in query.split(RegExp(r'&(?=[a-zA-Z]+=)'))) {
    final separator = pair.indexOf('=');
    if (separator < 1) {
      throw const FormatException("QR inválido");
    }
    final key = pair.substring(0, separator);
    if (!allowed.contains(key) || fields.containsKey(key)) {
      throw const FormatException("QR inválido");
    }
    try {
      final value = Uri.decodeComponent(pair.substring(separator + 1));
      fields[key] = (key == 're' || key == 'rr')
          ? value.replaceAll('&amp;', '&').replaceAll(RegExp(r'^ +| +$'), '')
          : value;
    } catch (_) {
      throw const FormatException("QR inválido");
    }
  }
  return fields;
}

BigInt invoiceUnits(String value) {
  final parts = value.split('.');
  return BigInt.parse(
    parts.first + (parts.length == 2 ? parts.last : '').padRight(6, '0'),
  );
}
