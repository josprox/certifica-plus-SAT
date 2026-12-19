import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sat_certifica/features/cfdi/data/replacement_xml.dart';
import 'package:sat_certifica/features/cfdi/presentation/cancellation_panel.dart';
import 'package:sat_certifica/features/cfdi/domain/cancellation.dart';
import 'package:xml/xml.dart';

const old = '11111111-1111-4111-8111-11111111111A',
    fresh = '22222222-2222-4222-8222-22222222222B';
String link(String id, {String kind = '04'}) =>
    '<c:CfdiRelacionados TipoRelacion="$kind"><c:CfdiRelacionado UUID="$id"/></c:CfdiRelacionados>';
String doc(
  String id, {
  String refs = '',
  String issuer = 'AAA010101AAA',
  String version = '4.0',
}) =>
    '''<c:Comprobante xmlns:c="http://www.sat.gob.mx/cfd/${version[0]}" Version="$version" Total="123" Sello="ABCD1234">
$refs<c:Emisor Rfc="$issuer"/><c:Receptor Rfc="XAXX010101000"/>
<c:Complemento><t:TimbreFiscalDigital xmlns:t="http://www.sat.gob.mx/TimbreFiscalDigital" UUID="$id"/></c:Complemento></c:Comprobante>''';
Replacement pair(String a, String b) =>
    matchReplacement((utf8.encode(a), utf8.encode(b)));
void main() {
  final before = doc(old, version: '3.3');
  final after = doc(
    fresh,
    refs: link(old, kind: '01') + link(old.toLowerCase()),
  );
  test(
    'Importa la relación 04 en ambos órdenes, mantiene el lote y usa motivo 01',
    () {
      for (final result in [pair(before, after), pair(after, before)]) {
        const previous = '33333333-3333-4333-8333-333333333333|02';
        final rows = result.append('', previous);
        expect(rows, '$previous\n$old|01|$fresh');
        final draft = cancellationDraft((
          issuer: result.original.issuer,
          rows: rows,
          withholding: false,
          date: DateTime(2026),
        ));
        final item = XmlDocument.parse(draft).findAllElements('Folio').last;
        expect(item.getAttribute('UUID'), old);
        expect(item.getAttribute('Motivo'), '01');
        expect(item.getAttribute('FolioSustitucion'), fresh);
        expect(() => result.append('BBB010101AAA', ''), throwsFormatException);
        expect(() => result.append('', rows), throwsFormatException);
        expect(() => result.append('', '$fresh|03'), throwsFormatException);
      }
    },
  );
  test(
    'Rechaza referencias falsas, ciclos, duplicados y mezcla de emisores',
    () {
      for (final other in [
        before,
        '<!DOCTYPE a>$after',
        doc(fresh, refs: link(old), issuer: 'BBB010101AAA'),
        doc(fresh, refs: '<c:Addenda>${link(old)}</c:Addenda>'),
        doc(
          fresh,
          refs: link(old)
              .replaceAll('c:', 'x:')
              .replaceFirst(
                ' TipoRelacion',
                ' xmlns:x="urn:otro" TipoRelacion',
              ),
        ),
        doc(fresh, refs: link(old, kind: '01')),
        doc(fresh, refs: link(old) + link(old)),
        doc(fresh, refs: link(fresh) + link(old)),
        doc(fresh, refs: link('abc') + link(old)),
        doc(fresh, refs: link(old)).replaceAll('TimbreFiscalDigital', 'Otro'),
      ]) {
        expect(() => pair(before, other), throwsFormatException);
      }
      expect(
        () => pair(doc(old, refs: link(fresh)), after),
        throwsFormatException,
      );
    },
  );
  testWidgets('Separación de capturas CFDI y retenciones', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: CancellationPanel(false)),
        ),
      ),
    );
    Future<void> switchForm() async {
      final toggle = find.text('Comprobantes de retenciones');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField).first, 'AAA010101AAA');
    await tester.enterText(find.byType(TextField).last, '$old|02');
    await switchForm();
    expect(find.text('AAA010101AAA'), findsNothing);
    expect(find.text('$old|02'), findsNothing);
    expect(find.text('Comparar dos XML para motivo 01'), findsNothing);
    await tester.enterText(find.byType(TextField).last, '$fresh|03');
    await switchForm();
    expect(find.text('$old|02'), findsOneWidget);
    expect(find.text('$fresh|03'), findsNothing);
  });
}
