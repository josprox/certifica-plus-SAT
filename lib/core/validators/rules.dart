bool _date(String value, int offset) {
  final year = 2000 + int.parse(value.substring(offset, offset + 2));
  final month = int.parse(value.substring(offset + 2, offset + 4));
  final day = int.parse(value.substring(offset + 4, offset + 6));
  final result = DateTime.utc(year, month, day);
  return result.month == month && result.day == day;
}

bool validRfc(String s) =>
    RegExp(r'^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{2}[0-9A]$').hasMatch(s) &&
    _date(s, s.length - 9);
bool validCurp(String s) =>
    RegExp(
      r'^[A-Z][AEIOUX][A-Z]{2}\d{6}[HMX](AS|BC|BS|CC|CL|CM|CS|CH|DF|DG|GT|GR|HG|JC|MC|MN|MS|NT|NL|OC|PL|QT|QR|SP|SL|SR|TC|TS|TL|VZ|YN|ZS|NE)[B-DF-HJ-NP-TV-Z]{3}[A-Z0-9]\d$',
    ).hasMatch(s) &&
    _date(s, 4);
bool validEmail(String s) =>
    s.length <= 254 && RegExp(r'^[\w.+-]+@[\w+-]+(?:\.[\w+-]+)+$').hasMatch(s);
void require(bool valid, String message) {
  if (!valid) throw FormatException(message);
}

void validatePassword(String s, String confirmation) {
  require(
    s.length >= 8 && s.length <= 256,
    'Usa de 8 a 256 caracteres en la nueva contraseña.',
  );
  require(
    s.codeUnits.every((c) => c <= 255),
    'Usa caracteres compatibles con ISO-8859-1 en la contraseña.',
  );
  require(s == confirmation, 'Las contraseñas no coinciden.');
}

String branchFile(String name) {
  var text = name
      .replaceAll(' ', '_')
      .replaceAll('{}', '__')
      .replaceAll('[]', '__');
  const sets = {
    'A': 'ÀÁÂÃÄÅ',
    'a': 'àáâãäå',
    'O': 'ÒÓÔÕÖØ',
    'o': 'òóôõöø',
    'E': 'ÈÉÊË',
    'e': 'èéêë',
    'I': 'ÌÍÎÏ',
    'i': 'ìíîï',
    'U': 'ÙÚÛÜ',
    'u': 'ùúûü',
    'c': 'Çç',
  };
  sets.forEach((letter, chars) {
    text = text.replaceAll(RegExp('[$chars]'), letter);
  });
  return text;
}

void validatePeriod({
  required DateTime start,
  required DateTime end,
  required DateTime now,
  required bool company,
  required bool representative,
  required bool seals,
}) {
  require(!now.isBefore(start), 'El certificado aún no está vigente.');
  if (seals) {
    require(
      now.isBefore(end),
      'Para solicitar sellos necesitas una e.firma vigente.',
    );
    return;
  }
  if (now.isBefore(end)) {
    require(
      !representative,
      'La e.firma de la empresa sigue vigente. Usa Renovar e.firma con su llave actual.',
    );
    return;
  }
  final expired = end.toLocal(), today = now.toLocal();
  final firstDay = DateTime(today.year - 1, today.month, today.day);
  require(
    !expired.isBefore(firstDay),
    'La e.firma venció hace más de un año. Consulta las opciones de atención presencial del SAT.',
  );
  require(
    company,
    'La e.firma está vencida. Si eres mayor de edad, solicita autorización en SAT ID y genera un .req en Renovación con SAT ID.',
  );
  require(
    representative,
    'La e.firma está vencida. Usa Persona moral si conservas al mismo representante legal.',
  );
}

void validateBranches(List<String> branches) {
  require(
    branches.isNotEmpty && branches.length <= 30,
    'Agrega entre 1 y 30 sucursales.',
  );
  final names = <String>{};
  for (final name in branches) {
    require(
      name.trim().isNotEmpty &&
          name.length <= 64 &&
          !RegExp(r'[/\\:*?"<>$|\x00-\x1f]').hasMatch(name),
      'Revisa el nombre de la sucursal. Máximo 64 caracteres y sin símbolos de ruta.',
    );
    require(
      names.add(branchFile(name).toUpperCase()),
      'Hay sucursales con nombres repetidos.',
    );
  }
}
