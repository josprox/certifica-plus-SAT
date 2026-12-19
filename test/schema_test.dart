import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/audit/domain/schema.dart';
import 'package:sat_certifica/features/audit/domain/chain.dart';
import 'package:sat_certifica/features/audit/presentation/audit_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final rules = SchemaRules(File('assets/sat/schema.gz').readAsBytesSync());
  final sample = File('assets/sandbox/chain.xml').readAsStringSync();
  List<String> check(String source) =>
      rules.check(readFiscalXml(utf8.encode(source)));
  final fixture = sample.replaceFirst(
    'Version="4.0"',
    'Version="4.0" Sello="abc" Certificado="abc"',
  );
  test('Reglas CFDI, catálogos, calendario y precisión decimal', () {
    expect(check(fixture), isEmpty);
    expect(
      check(sample),
      containsAll([
        'Comprobante · Sello obligatorio',
        'Comprobante · Certificado obligatorio',
      ]),
    );
    for (final mutation in [
      ('MXN', 'ZZZ', 'Moneda'),
      ('01000', 'A1000', 'LugarExpedicion'),
      ('2025-04-01', '2025-02-29', 'Fecha'),
      ('100.00', '100.0000001', 'SubTotal'),
      ('E48', 'XXXINVALID', 'ClaveUnidad'),
      ('c:Emisor', 'c:Otro', 'Emisor'),
    ]) {
      expect(
        check(fixture.replaceFirst(mutation.$1, mutation.$2)).join(),
        contains(mutation.$3),
      );
    }
  });
  test('Complementos sin catálogo y atributos extra se informan', () {
    final errors = check(
      fixture
          .replaceFirst('Cantidad=', 'Extra="x" Cantidad=')
          .replaceFirst(
            '</c:Comprobante>',
            '<c:Complemento><demo/></c:Complemento></c:Comprobante>',
          ),
    );
    expect(errors.join(), contains('Extra'));
    expect(errors.join(), contains('sin esquema local'));
  });
  test(
    'Sandbox carga recursos empacados y distingue la ausencia de firma',
    () async {
      final vm = AuditModel(true);
      await vm.load(sample: true);
      expect(vm.error, isNull);
      expect(vm.issues, hasLength(2));
      expect(vm.result?.seal, 'Falta el sello');
      vm.dispose();
    },
  );
}
