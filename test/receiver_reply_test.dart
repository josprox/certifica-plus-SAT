import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/cfdi/domain/receiver_reply.dart';
import 'package:sat_certifica/features/cfdi/presentation/cancellation_panel.dart';
import 'package:xml/xml.dart';

const a = '00000000-0000-4000-8000-000000000001';
const b = '00000000-0000-4000-8000-000000000002';
ReplyDraft prepare(String rows) => receiverReply((
  receiver: 'AAA010101AAA',
  pac: 'BBB010101AAA',
  rows: rows,
  date: DateTime(2026, 1, 1),
));

void main() {
  test('Respuestas explícitas sin firma, conservan orden', () {
    final draft = prepare('$a|Rechazo\n$b\tAceptación');
    expect(draft.accepted, 1);
    expect(draft.rejected, 1);
    final root = XmlDocument.parse(draft.xml).rootElement;
    expect(root.getAttribute('RfcReceptor'), 'AAA010101AAA');
    expect(root.getAttribute('RfcPacEnviaSolicitud'), 'BBB010101AAA');
    expect(root.childElements.map((e) => e.name.local), ['Folios', 'Folios']);
    expect(root.childElements.map((e) => e.childElements.last.innerText), [
      'Rechazo',
      'Aceptacion',
    ]);
  });
  test('Sin decisión por defecto y sin contradicciones', () {
    for (final rows in [
      '',
      '$a|',
      '$a|sí',
      '$a|Rechazo\n$a|Aceptación',
      'x|Rechazo',
      '$a|Rechazo|',
    ]) {
      expect(() => prepare(rows), throwsFormatException);
    }
  });
  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('Capturas independientes en ambos roles a $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 870);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: CancellationPanel(false)),
          ),
        ),
      );
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byType(TextField).first, 'CCC010101AAA');
      await tap('Receptor');
      expect(find.text('CCC010101AAA'), findsNothing);
      for (final (i, value) in [
        'AAA010101AAA',
        'BBB010101AAA',
        '$a|Rechazo',
      ].indexed) {
        await tester.enterText(find.byType(TextField).at(i), value);
      }
      await tap('Emisor');
      expect(find.text('CCC010101AAA'), findsOneWidget);
      await tap('Receptor');
      expect(find.text('$a|Rechazo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
