import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/core/validators/rfc_calculator.dart';

void main() {
  test('Comparación con los casos completos de calcula-rfc', () {
    for (final row in [
      ['MA GLORIA', 'NAVARRO', 'VILLASANA', '1956-03-29', 'NAVG560329621'],
      ['Josué', 'Zarzosa', 'de la Torre', '05/08/1987', 'ZATJ870805CK6'],
      ['ELIUD', 'OROZCO', 'GOMEZ', '1952-07-11', 'OOGE520711151'],
      ['SATURNINA', 'ANGEL', 'CRUZ', '1921-11-12', 'AECS211112JPA'],
    ]) {
      expect(estimateRfc(row[0], row[1], row[2], row[3]), row[4]);
      expect(rfcChecksum(row[4]), isTrue);
    }
  });
  test('Partículas, apellido único, homoclave y errores de captura', () {
    String calc(String n, String p, String m) =>
        estimateRfc(n, p, m, '1970-12-13');
    expect(calc('Eric', 'Mc Gregor', 'Von Juarez'), startsWith('GEJE'));
    expect(calc('Juan', '', 'Martínez'), startsWith('MAJU'));
    expect(calc('Ingrid', 'Bueno', 'Ezquerra'), startsWith('BUEX'));
    expect(calc('Juan', 'Muñoz', 'Ortega').substring(10, 12), 'T6');
    expect(calc('Jesus', 'Argüelles', 'Ortega').substring(10, 12), 'JF');
    expect(calc('Juan', 'Perez&Gomez', 'Garcia').substring(10, 12), '2R');
    expect(rfcChecksum('XAXX010101000'), isTrue);
    expect(rfcChecksum('NAVG560329622'), isFalse);
    expect(
      () => estimateRfc('Jose', 'Diaz', '', '31/04/2020'),
      throwsFormatException,
    );
    expect(() => calc('Juan', 'Pérez@', ''), throwsFormatException);
  });
}
