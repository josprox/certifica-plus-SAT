import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/audit/domain/issuer_check.dart';
import 'package:sat_certifica/features/audit/domain/chain.dart';

void main() {
  final source = File('assets/sat/issuers.json').readAsStringSync();
  final rules = File('assets/sat/chains.json').readAsStringSync();
  final sample = File('assets/sandbox/chain.xml').readAsStringSync();
  final refs = IssuerReferences(source);
  test('El catálogo de referencias no admite cambios silenciosos', () {
    expect(
      () => IssuerReferences(source.replaceAll('true', 'false')),
      throwsFormatException,
    );
  });
  test('Sin certificado válido no se acredita el RFC ni la autoridad', () {
    final root = readFiscalXml(utf8.encode(sample));
    root.removeAttribute('Certificado');
    expect(refs.inspect(root).single, contains('Sin certificado'));
    root.setAttribute('Certificado', 'AA==');
    expect(refs.inspect(root).single, startsWith('No se pudo'));
  });
  test('El timbre sin certificado no hereda resultados del emisor', () {
    final result = auditWithReferences((
      utf8.encode(sample),
      rules,
      null,
      source,
    ));
    expect(result.issuerChecks, isNotEmpty);
    expect(result.stampChecks, isEmpty);
  });
}
