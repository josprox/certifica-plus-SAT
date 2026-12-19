import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/public_data/domain/csf.dart';
import 'package:sat_certifica/features/public_data/presentation/csf_panel.dart';

void main() {
  test('Validador de QR restringido al SAT y bloqueado en Sandbox', () async {
    const key = '00000000000_AAA010101AAA';
    final uri = CifReference.parse(key).uri.toString();
    expect(CifReference.parse(uri).rfc, 'AAA010101AAA');
    for (final bad in [
      uri.replaceFirst('https', 'http'),
      uri.replaceFirst('.mx', '.mx.example'),
      uri.replaceFirst('siat', 'otro@siat'),
      '$uri&D3=$key',
      '$uri#test',
      uri.replaceFirst('D1=10', 'D1=20'),
      '000_AAA010101AAA',
    ]) {
      expect(() => CifReference.parse(bad), throwsFormatException);
    }
    final vm = CsfModel(true);
    await vm.inspect(key);
    await vm.open();
    expect(vm.error, isNotNull);
    vm.dispose();
  });
  test('Página guardada, caracteres escapados y sin scripts', () {
    final data = utf8.encode(
      '<script>ignored</script><tr role="row"><td role="gridcell"><span style="font-weight: bold;">Nombre:</span></td><td role="gridcell" style="text-align:left;">A &amp; B</td></tr>',
    );
    expect(readCsf(data).single, ('Nombre', 'A & B'));
    expect(() => readCsf(utf8.encode('<html/>')), throwsFormatException);
  });
}
