import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/public_data/domain/diot_countries.dart';
import 'package:sat_certifica/features/public_data/domain/batch.dart';
import 'package:sat_certifica/features/public_data/presentation/diot_editor.dart';

void main() {
  test('No se pierden importes ni se admiten columnas extra', () {
    const input = '02|AAA010101AAA|25000|5|4001|7|8|9|10|02';
    final r = diotRows(input, domestic: true).single;
    expect(r[21], '4001');
    expect(r.last, '02');
    expect(prepareBatch(input, diot: true, domestic: true), r.join('|'));
    expect(() => diotRows('$input|88', domestic: true), throwsFormatException);
    expect(() => validateDiotRow(r..[4] = 'abc|def', 0), throwsFormatException);
  });
  test('Campos del proveedor global y extranjero', () {
    final r = List.filled(54, '')
      ..[0] = '15'
      ..[1] = '87'
      ..[53] = '01';
    void check() => validateDiotRow(r, 0);
    expect(check, throwsFormatException);
    r[2] = 'XAXX010101000';
    check();
    r[3] = 'ID';
    expect(check, throwsFormatException);
    r[0] = '05';
    r[1] = '07';
    r[2] = '';
    r[5] = 'ZZZ';
    expect(check, throwsFormatException);
    r[4] = 'Ejemplo';
    expect(check, throwsFormatException);
    r[6] = 'Lugar';
    check();
    r[5] = 'USA';
    expect(check, throwsFormatException);
    r[6] = '';
    r[11] = '9' * 14;
    check();
    r[11] = '9' * 15;
    expect(check, throwsFormatException);
  });
  test('Valida las 249 claves de DIOT en el TXT y rechaza claves ajenas', () {
    expect(diotCountries.length, 249);
    final r = List.filled(54, '')
      ..[0] = '05'
      ..[1] = '07'
      ..[3] = 'ID'
      ..[4] = 'Empresa'
      ..[53] = '02';
    for (final code in diotCountries.keys) {
      r[5] = code;
      r[6] = code == 'ZZZ' ? 'Otra jurisdicción' : '';
      expect(prepareBatch(r.join('|'), diot: true), r.join('|'));
    }
    r[6] = '';
    for (final invalid in ['AAA', 'MEX', 'US', 'zzz', 'ZZZ', 'usa']) {
      r[5] = invalid;
      expect(
        () => prepareBatch(r.join('|'), diot: true),
        throwsFormatException,
      );
    }
  });
  for (final width in [360, 768, 1440]) {
    testWidgets('DIOT edición en $width sin alterar otros registros', (
      t,
    ) async {
      await t.binding.setSurfaceSize(Size(width.toDouble(), 760));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final r = expandDomestic('02|AAA010101AAA|25000||4000|||||01'.split('|'))
        ..[47] = '28';
      final other = List.generate(54, (i) => '${i + 1}')
        ..[0] = '05'
        ..[1] = '07'
        ..[2] = ''
        ..[6] = ''
        ..[5] = 'USA'
        ..[53] = '02';
      String? result;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showDialog<String>(
                    context: context,
                    builder: (_) => DiotEditor([r, other]),
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Abrir'));
      await t.enterText(find.byKey(const ValueKey(3)), 'BBB010101BB1');
      await tap(find.byTooltip('Siguiente'));
      final country = find.byKey(const ValueKey(6));
      await t.ensureVisible(country);
      await t.pumpAndSettle();
      await tap(country);
      await t.enterText(find.byType(TextField).last, 'canada');
      await t.pumpAndSettle();
      await tap(find.text('Canadá'));
      expect(find.text('6 · CAN · Canadá'), findsOneWidget);
      await tap(country);
      await t.enterText(find.byType(TextField).last, 'usa');
      await t.pumpAndSettle();
      await tap(find.text('Estados Unidos'));
      await tap(find.byTooltip('Anterior'));
      expect(find.text('BBB010101BB1'), findsOneWidget);
      await tap(find.text('Aplicar captura'));
      expect(r[2], 'AAA010101AAA');
      expect(
        result,
        '${r.join('|').replaceFirst('AAA010101AAA', 'BBB010101BB1')}\r\n${other.join('|')}',
      );
      await tap(find.text('Abrir'));
      await tap(find.byTooltip('Añadir proveedor'));
      await tap(find.text('Aplicar captura'));
      expect(find.textContaining('Registro 3'), findsOneWidget);
      await tap(find.text('Cancelar'));
      await tap(find.text('Seguir editando'));
      expect(find.text('Proveedor 3 de 3'), findsOneWidget);
      await tap(find.text('Cancelar'));
      await tap(find.text('Descartar captura'));
      expect(result, isNull);
    });
  }
}
