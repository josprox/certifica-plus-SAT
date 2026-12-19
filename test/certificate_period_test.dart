import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/audit/domain/certificate_period.dart';
import 'package:sat_certifica/core/crypto/certifica.dart';
import 'package:sat_certifica/core/crypto/verify.dart';

void main() {
  final start = DateTime.utc(2022, 1, 1, 6), end = DateTime.utc(2023, 1, 1, 6);
  CertificatePeriod at(String? value) => checkPeriod(value, start, end);
  test('Compara el instante explícito sin usar la hora del dispositivo', () {
    expect(at('2022-01-01T00:00:00-06:00'), CertificatePeriod.inside);
    expect(at('2022-01-01T00:00:00-05:00'), CertificatePeriod.before);
    expect(at('2023-01-01T06:00:00Z'), CertificatePeriod.inside);
    expect(at('2023-01-01T06:00:01Z'), CertificatePeriod.after);
  });
  test('No fuerza una zona en el límite de vigencia', () {
    expect(at('2022-01-01T00:00:00'), CertificatePeriod.uncertain);
    expect(at('2023-01-01T00:00:00'), CertificatePeriod.uncertain);
    expect(at('2022-03-12T10:00:00'), CertificatePeriod.inside);
    expect(at('2021-11-30T10:00:00'), CertificatePeriod.before);
    expect(at('2023-01-02T00:00:00'), CertificatePeriod.after);
  });
  test('Fechas imposibles, ausentes e intervalos vacíos', () {
    for (final value in [
      null,
      '2022-02-29T11:00:00',
      '2022-02-01T25:00:00',
      '2022-04-18T00:00:00+15:00',
      '',
    ]) {
      expect(at(value), CertificatePeriod.invalid);
    }
    expect(
      checkPeriod('2022-01-01T15:00:00', end, start),
      CertificatePeriod.disjoint,
    );
  });
  test('Identifica PAC y MEGAPAC en la unidad organizativa', () {
    const id = 'AAA010101AAA';
    for (final ou in ['PAC$id', 'MEGAPAC${id}01']) {
      expect(pacNotice(ou, id), contains('coincide'));
      expect(pacNotice(ou, 'BBB010101AAA'), contains('difiere'));
    }
    expect(pacNotice('OTRO$id', id), contains('No se pudo'));
    expect(pacNotice(null, null), contains('No se pudo'));
  });
  test('Las cuatro autoridades corresponden a sus raíces fijadas', () {
    final refs =
        jsonDecode(File('assets/sat/issuers.json').readAsStringSync()) as List;
    expect(refs.length, 4);
    for (final (i, ref) in refs.indexed) {
      final ca = PublicCertificate(base64Decode(ref['der']));
      final root = PublicCertificate(base64Decode(ref['root']));
      final other = PublicCertificate(base64Decode(refs[(i + 1) % 4]['root']));
      expect(signedByReference(ca, root), isTrue);
      expect(signedByReference(ca, other), isFalse);
      final copy = ca.raw.sublist(0);
      copy.last ^= 1;
      expect(
        () => signedByReference(PublicCertificate(copy), root),
        throwsFormatException,
      );
    }
  });
}
