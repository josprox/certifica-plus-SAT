/// Historical check only. The computer's timezone never enters this calculation.
enum CertificatePeriod { inside, before, after, uncertain, invalid, disjoint }

final _iso = RegExp(
  r'^\d{4}-\d\d-\d\dT(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,6})?(Z|[+-](?:(?:0\d|1[0-3]):[0-5]\d|14:00))?$',
);

CertificatePeriod checkPeriod(String? value, DateTime start, DateTime end) {
  if (start.isAfter(end)) {
    return CertificatePeriod.disjoint;
  }
  final match = value == null ? null : _iso.firstMatch(value);
  if (match == null || value == null) {
    return CertificatePeriod.invalid;
  }
  final date = value.substring(0, 10);
  if (DateTime.tryParse('${date}T00:00:00Z')
          ?.toIso8601String()
          .substring(0, 10) !=
      date) {
    return CertificatePeriod.invalid;
  }
  final local = match.group(1) == null;
  final at = DateTime.tryParse(local ? '${value}Z' : value);
  if (at == null) {
    return CertificatePeriod.invalid;
  }
  // A local CFDI timestamp can represent several instants. Cover Mexican
  // offsets UTC-5 through UTC-8 without guessing a municipality or DST rule.
  final first = local ? at.add(const Duration(hours: 5)) : at;
  final last = local ? at.add(const Duration(hours: 8)) : at;
  if (last.isBefore(start)) {
    return CertificatePeriod.before;
  }
  if (first.isAfter(end)) {
    return CertificatePeriod.after;
  }
  if (first.isBefore(start) || last.isAfter(end)) {
    return CertificatePeriod.uncertain;
  }
  return CertificatePeriod.inside;
}

String periodNotice(
  String? date,
  DateTime start,
  DateTime end, {
  required bool chain,
}) {
  final subject = chain ? 'certificado y autoridades locales' : 'certificado';
  final status = switch (checkPeriod(date, start, end)) {
    CertificatePeriod.inside => 'Fecha dentro del periodo',
    CertificatePeriod.before => 'Fecha anterior al periodo',
    CertificatePeriod.after => 'Fecha posterior al periodo',
    CertificatePeriod.uncertain => 'El huso horario puede cambiar el resultado',
    CertificatePeriod.invalid => 'No se pudo interpretar la fecha del XML',
    CertificatePeriod.disjoint => 'Periodos sin superposición',
  };
  return '$status · $subject.';
}

String pacNotice(String? branch, String? expected) {
  final id = RegExp(r'^(?:MEGA)?PAC([A-ZÑ&]{3}\d{6}[A-Z0-9]{3})')
      .firstMatch(branch ?? '')
      ?.group(1);
  if (id == null || expected == null || expected.isEmpty) {
    return 'No se pudo comparar el RFC del PAC con el certificado del timbre.';
  }
  return id == expected
      ? 'El RFC del PAC coincide con el certificado del timbre.'
      : 'El RFC del PAC difiere del certificado del timbre.';
}
