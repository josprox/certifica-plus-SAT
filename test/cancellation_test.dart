import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/cfdi/domain/cancellation.dart';

void main() {
  const a = '00000000-0000-4000-8000-000000000001',
      b = '00000000-0000-4000-8000-000000000002';
  String draft(String rows) => cancellationDraft((
    issuer: 'AAA010101AAA',
    rows: rows,
    withholding: false,
    date: DateTime(2025),
  ));
  test('Acepta cuatro motivos sin emitir ni firmar', () {
    expect(draft('$a|01|$b'), contains('FolioSustitucion="$b"'));
    for (final reason in ['02', '03', '04']) {
      final xml = draft('$a|$reason');
      expect(xml, isNot(contains('FolioSustitucion')));
      expect(xml, isNot(contains('Signature')));
    }
  });
  test(
    'Rechaza sustituciones ambiguas, lotes repetidos y folios inválidos',
    () {
      for (final rows in [
        '',
        '$a|01',
        '$a|01|$a',
        '$a|02|$b',
        '$a|05',
        '$a|01|$b\n$b|02',
        '$a|03\n$a|04',
        'x|04',
      ]) {
        expect(() => draft(rows), throwsFormatException);
      }
    },
  );
}
