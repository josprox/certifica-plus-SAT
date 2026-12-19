import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/audit/domain/draft.dart';
import 'package:sat_certifica/features/audit/domain/chain.dart';
import 'package:sat_certifica/features/audit/domain/schema.dart';

void main() {
  final schema = File('assets/sat/schema.gz').readAsBytesSync();
  final rules = File('assets/sat/chains.json').readAsStringSync();
  test('Borrador estable, escape y ausencia de credenciales', () {
    final value = buildDraft((draftExample, schema, rules, false));
    expect(value, draftXml(draftExample));
    expect(value, isNot(contains('Sello=')));
    expect(value, isNot(contains('Certificado=')));
    expect(
      draftXml(draftExample.replaceFirst('Prueba local', 'A & B')),
      contains('A &amp; B'),
    );
    expect(
      () => draftXml(draftExample.replaceFirst('Fecha', 'Certificado')),
      throwsFormatException,
    );
    expect(
      () => buildDraft((
        draftExample.replaceFirst('MXN', 'ZZZ'),
        schema,
        rules,
        false,
      )),
      throwsFormatException,
    );
  });
  test('Sandbox firma con certificado efímero y detecta cambios', () {
    final xml = buildDraft((draftExample, schema, rules, true));
    expect(validateSchema((utf8.encode(xml), schema)), isEmpty);
    expect(
      auditXml((utf8.encode(xml), rules, null)).seal,
      startsWith('Firma verificada'),
    );
    expect(
      auditXml((
        utf8.encode(xml.replaceFirst('Prueba local', 'Modificado')),
        rules,
        null,
      )).seal,
      startsWith('No se pudo'),
    );
  });
  test(
    'La firma del timbre se comprueba aparte y se vincula al sello del emisor',
    () {
      final (xml, cert) = simulatedStamp((schema, rules));
      final body = utf8.decode(xml);
      final result = auditXml((xml, rules, cert));
      expect(validateSchema((xml, schema)), isEmpty);
      expect(result.seal, startsWith('Firma verificada'));
      expect(result.stampSeal, startsWith('Firma verificada'));
      expect(
        auditXml((xml, rules, null)).stampSeal,
        startsWith('Sin verificar'),
      );
      final modified = utf8.encode(
        body.replaceFirst('SIMULACION LOCAL', 'OTRO TEXTO'),
      );
      final changed = auditXml((modified, rules, cert));
      expect(changed.seal, result.seal);
      expect(changed.stampSeal, startsWith('No se pudo'));
      final unlinked = utf8.encode(
        body.replaceFirst('SelloCFD="', 'SelloCFD="x'),
      );
      expect(
        auditXml((unlinked, rules, cert)).stampSeal,
        contains('no coincide'),
      );
    },
  );
}
