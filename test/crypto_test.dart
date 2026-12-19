import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';
import 'package:sat_certifica/core/crypto/certifica.dart';
import 'package:sat_certifica/core/crypto/der.dart';
import 'package:sat_certifica/core/crypto/verify.dart';
import 'package:sat_certifica/features/certifica/application/bundle.dart';
import 'package:sat_certifica/core/crypto/keys.dart';
import 'package:sat_certifica/core/validators/rules.dart';
import 'package:sat_certifica/features/certifica/domain/request.dart';
import 'package:sat_certifica/features/certifica/application/generate.dart';

void main() {
  test('Rutas de renovación y límites de vigencia', () {
    final now = DateTime(2026, 12, 18, 15);
    void check(
      DateTime end, {
      bool legal = false,
      bool company = false,
      bool seals = false,
    }) => validatePeriod(
      start: DateTime(2022),
      end: end,
      now: now,
      company: company,
      representative: legal,
      seals: seals,
    );
    check(DateTime(2027));
    check(DateTime(2025, 12, 18), legal: true, company: true);
    expect(
      () => check(DateTime(2025, 12, 17), legal: true, company: true),
      throwsFormatException,
    );
    expect(() => check(now), throwsFormatException);
    expect(() => check(now, seals: true), throwsFormatException);
    expect(() => check(now, company: true), throwsFormatException);
    expect(
      () => check(DateTime(2027), company: true, legal: true),
      throwsFormatException,
    );
    expect(() => validateBranches(['México', 'Mexico']), throwsFormatException);
  });
  test('RFC, CURP, fecha y correo', () {
    expect(validRfc('AAAA010101AA1'), isTrue);
    expect(validRfc('AAA000229AA1'), isTrue);
    expect(validRfc('AAA010229AA1'), isFalse);
    expect(validCurp('AAAA010101HDFBBB01'), isTrue);
    expect(validCurp('AAAA010101HZZBBB01'), isFalse);
    expect(validEmail('demo+sat@example.org'), isTrue);
    expect(validEmail('abc@@abc.mx'), isFalse);
  });
  test('Contraseña, pistas y sucursales', () {
    expect(() => validatePassword('1234567', '1234567'), throwsFormatException);
    expect(
      () => validatePassword('12345678', '12345679'),
      throwsFormatException,
    );
    expect(() => validateBranches(['Sur', 'sur']), throwsFormatException);
    expect(() => validateBranches(['../Centro']), throwsFormatException);
    expect(
      () => validateBranches(List.generate(31, (i) => '$i')),
      throwsFormatException,
    );
    expect(
      const Job(
        FlowType.alta,
        rfc: 'AAAA010101AA1',
        curp: 'AAAA010101HDFBBB01',
        mail: 'demo@example.org',
        password: 'Ejemplo1',
        confirmation: 'Ejemplo1',
        hint: 'Mi ejemplo1',
      ).run,
      throwsFormatException,
    );
  });
  test('El lector rechaza DER corrupto', () {
    expect(() => Certificate(bytes([48, 128])), throwsFormatException);
    expect(() => decryptKey(bytes([48, 0]), 'bad'), throwsFormatException);
  });
  test('Alta en compute, PKCS#8 y verificación de la firma RSA', () async {
    const pass = 'PruebaÑ123!';
    final outputs = await compute(
      process,
      const Job(
        FlowType.alta,
        rfc: 'AAAA010101AA1',
        curp: 'AAAA010101HDFBBB01',
        mail: 'demo@example.org',
        password: pass,
        confirmation: pass,
      ),
    );
    final encrypted = outputs.values.first;
    expect(() => decryptKey(encrypted, 'incorrecta'), throwsFormatException);
    final key = decryptKey(encrypted, pass);
    expect(key.modulus!.bitLength, 2048);
    final seal = request(
      key,
      'AAAA010101AA1',
      'AAAA010101HDFBBB01',
      '',
      branch: 'Sucursal',
      name: 'EJEMPLO',
    );
    final package = bundle({'CSD_1.req': seal});
    expect(verifySealRequests(package, 'AAAA010101AA1'), 1);
    expect(
      () => verifySealRequests(package, 'AAAA010101AA2'),
      throwsFormatException,
    );
    expect(
      () => verifySealRequests(
        bundle({'CSD.req': outputs.values.last}),
        'AAAA010101AA1',
      ),
      throwsFormatException,
    );
    expect(
      () => verifyRequest(seal, expected: RequestKind.identity),
      throwsFormatException,
    );
    final damaged = bytes(seal);
    damaged.last ^= 1;
    expect(
      () => verifySealRequests(bundle({'CSD.req': damaged}), 'AAAA010101AA1'),
      throwsFormatException,
    );
    final csr = Node.parse(outputs.values.last).children;
    expect(csr.first.children[2].raw, publicInfo(key));
    final verifier = RSASigner(SHA1Digest(), '06052b0e03021a')
      ..init(
        false,
        PublicKeyParameter<RSAPublicKey>(
          RSAPublicKey(key.modulus!, key.publicExponent!),
        ),
      );
    expect(
      verifier.verifySignature(
        csr.first.raw,
        RSASignature(csr.last.value.sublist(1)),
      ),
      isTrue,
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
