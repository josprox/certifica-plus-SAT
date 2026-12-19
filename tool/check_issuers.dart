import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

import 'package:sat_certifica/features/audit/domain/chain.dart';
import 'package:sat_certifica/features/audit/domain/certificate_period.dart';
import 'package:sat_certifica/features/audit/domain/issuer_check.dart';
import 'package:sat_certifica/core/crypto/certifica.dart';

void main() {
  final refs = IssuerReferences(
    File('assets/sat/issuers.json').readAsStringSync(),
  );
  final results =
      jsonDecode(File('build/issuers.json').readAsStringSync()) as Map;
  final fixture = File(
    '../python-satcfdi/tests/test_pac_finkok/test_finkok_issue.xml',
  ).readAsBytesSync();
  final sample = readFiscalXml(fixture);
  final first = refs.inspect(sample);
  if (!first.first.contains('coincide') || !first.last.contains('de prueba')) {
    throw StateError(first.join(' '));
  }
  sample
      .findElements('Emisor', namespaceUri: sample.name.namespaceUri)
      .single
      .setAttribute('Rfc', 'BBB010101AAA');
  if (!refs.inspect(sample).first.contains('difiere')) {
    throw StateError('RFC ajeno no detectado');
  }
  stdout.writeln(
    'RFC original, sustitución y autoridad de pruebas distinguidos.',
  );
  final historical =
      jsonDecode(File('build/issuer_periods.json').readAsStringSync()) as Map;
  int times = 0;
  final totals = <String, int>{};
  int diffs = 0;
  int altered = 0;
  for (final item in results.entries) {
    final node = readFiscalXml(File('../${item.key}').readAsBytesSync());
    final cert = PublicCertificate(
      base64Decode(
        node.getAttribute('Certificado')!.replaceAll(RegExp(r'\s'), ''),
      ),
    );
    Reference? ref;
    try {
      ref = refs.match(cert);
    } on FormatException {
      ref = null;
    }
    if ((ref != null) != item.value) {
      diffs++;
    }
    if (ref != null) {
      if (historical.containsKey(item.key)) {
        final time =
            node.getAttribute('Fecha') ?? node.getAttribute('FechaExp')!;
        final date = DateTime.parse(
          RegExp(r'(Z|[+-]\d\d:\d\d)$').hasMatch(time) ? time : '${time}Z',
        );
        for (final (i, hours) in [5, 8].indexed) {
          final at = RegExp(r'(Z|[+-]\d\d:\d\d)$').hasMatch(time)
              ? date
              : date.add(Duration(hours: hours));
          final ok = [cert, ref.ca, ref.root].every(
            (c) =>
                checkPeriod(at.toIso8601String(), c.start, c.end) ==
                CertificatePeriod.inside,
          );
          if (ok != historical[item.key][i]) {
            diffs++;
          }
          times++;
        }
      }
      final changed = cert.raw.sublist(0);
      changed.last ^= 1;
      try {
        if (refs.match(PublicCertificate(changed)) != null) {
          diffs++;
        }
      } on FormatException {
        // A signature mismatch is the expected outcome.
      }
      altered++;
    }
    final key = ref?.label ?? 'sin coincidencia';
    totals[key] = (totals[key] ?? 0) + 1;
  }
  stdout.writeln(
    'Referencias · $totals · $times fechas · $altered alteraciones · $diffs diferencias',
  );
  if (diffs != 0 || results.isEmpty || times == 0) {
    exitCode = 1;
  }
}
