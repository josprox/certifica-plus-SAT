import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/public_data/domain/sua.dart';

void main() {
  test('IMSS posiciones fijas, folio y días', () {
    final x = SuaFile.movements;
    final row = suaText((x.sample, x));
    expect(row, 'A0000000000010101010100701022025        000032050');
    expect(row.length, 49);
    expect(
      suaText(('A0000000000|01010101010|12|29022024|AB123456|4|', x))
          .substring(32),
      'AB123456040000000',
    );
    for (final bad in [
      x.sample.replaceFirst('01022025', '29022025'),
      x.sample.replaceFirst('320.50', '320.501'),
      x.sample.replaceFirst('|07|', '|11|'),
    ]) {
      expect(() => suaText((bad, x)), throwsFormatException);
    }
  });
  test('INFONAVIT tres escalas de descuento y duplicados', () {
    final x = SuaFile.loans;
    for (final row in [
      ('1|12.50', '00125000'),
      ('2|12345.67', '12345670'),
      ('3|123.4567', '01234567'),
    ]) {
      final line = suaText((x.sample.replaceFirst('1|12.50', row.$1), x));
      expect(line.length, 52);
      expect(line.substring(43, 51), row.$2);
    }
    expect(
      () => suaText(('${x.sample}\n${x.sample}', x)),
      throwsFormatException,
    );
  });
}
