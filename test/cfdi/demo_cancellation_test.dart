import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:sat_certifica/features/cfdi/presentation/cancellation_panel.dart';
import 'package:sat_certifica/features/cfdi/presentation/receiver_panel.dart';

void main() {
  const id = '00000000-0000-4000-8000-000000000001';
  const second = '00000000-0000-4000-8000-000000000002';
  final certs = <String>{};
  XmlElement inspect(String xml, bool demo) {
    final root = XmlDocument.parse(xml).rootElement;
    const ds = 'http://www.w3.org/2000/09/xmldsig#';
    final signatures = root.findElements('Signature', namespaceUri: ds);
    if (demo) {
      expect(root.childElements.last, signatures.single);
      expect(
        signatures.single
            .findAllElements('Reference', namespaceUri: ds)
            .single
            .getAttribute('URI'),
        '',
      );
      expect(
        certs.add(
          signatures.single
              .findAllElements('X509Certificate', namespaceUri: ds)
              .single
              .innerText,
        ),
        isTrue,
      );
      expect(xml, contains('DEMO LOCAL SIN VALIDEZ FISCAL'));
    } else {
      expect(signatures, isEmpty);
      expect(xml, isNot(contains('X509Certificate')));
    }
    return root;
  }

  for (final sandbox in [false, true]) {
    test('Emisor CFDI y retenciones · sandbox $sandbox', () async {
      for (final retention in [false, true]) {
        final vm = CancellationModel(sandbox: sandbox)..withholding = retention;
        addTearDown(vm.dispose);
        await vm.generate('A&A010101AAA', '$id|01|$second');
        expect(vm.error, isNull);
        final root = inspect(vm.draft!, sandbox);
        expect(root.getAttribute('RfcEmisor'), 'A&A010101AAA');
        expect(
          root.name.namespaceUri,
          retention
              ? 'http://www.sat.gob.mx/esquemas/retencionpago/1'
              : 'http://cancelacfd.sat.gob.mx',
        );
        expect(
          root.findAllElements('Folio').single.getAttribute('FolioSustitucion'),
          second,
        );
        await vm.generate('A&A010101AAA', '$id|01');
        expect(vm.draft, isNull);
        expect(vm.error, isNotNull);
      }
    });
    test('Receptor conserva ambas decisiones · sandbox $sandbox', () async {
      final vm = ReceiverModel(sandbox: sandbox);
      addTearDown(vm.dispose);
      await vm.generate((
        receiver: 'AAA010101AAA',
        pac: 'BBB010101AAA',
        date: DateTime(2026),
        rows: '$id|Aceptación\n$second|Rechazo',
      ));
      expect(vm.error, isNull);
      final reply = vm.reply!;
      expect((reply.accepted, reply.rejected), (1, 1));
      final root = inspect(reply.xml, sandbox);
      expect(root.findAllElements('Respuesta').map((n) => n.innerText), [
        'Aceptacion',
        'Rechazo',
      ]);
      vm.reset();
      expect(vm.reply, isNull);
    });
  }
}
