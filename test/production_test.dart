import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sat_certifica/app/app.dart';
import 'package:sat_certifica/features/cfdi/data/sat_lookup.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';
import 'package:sat_certifica/features/cfdi/domain/environment.dart';

import 'package:sat_certifica/features/public_data/presentation/csf_panel.dart';

void main() {
  testWidgets('La consulta pública 32-D sólo se ofrece en producción', (
    tester,
  ) async {
    for (final sandbox in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CsfPanel(sandbox, key: ValueKey(sandbox)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Consulta pública 32-D por RFC o CURP'),
        sandbox ? findsNothing : findsOneWidget,
      );
      expect(find.textContaining('Opinión Positiva'), findsNothing);
    }
  });
  test('Producción no abre una conexión para un folio del sandbox', () async {
    int called = 0;
    final api = SatLookup(
      clientFactory: () {
        called++;
        throw StateError('Cliente inesperado');
      },
    );
    for (final example in SandboxExample.values) {
      await expectLater(
        api.consult(example.invoice),
        throwsA(isA<LookupFailure>()),
      );
    }
    expect(called, 0);
  });
  testWidgets(
    'Protege la captura antes de cambiar de herramienta, ambiente o sección',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MyApp());
      Future<void> tap(String text) async {
        final f = find.text(text).first;
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap('Datos');
      await tap('Cancelación');
      await tester.enterText(find.byType(TextField).first, 'AAA010101AAA');
      await tester.pumpAndSettle();
      await tap('DIOT');
      await tap('Seguir editando');
      expect(find.text('AAA010101AAA'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cfdi-environment')));
      await tester.pumpAndSettle();
      await tap('Seguir editando');
      await tap('Inicio');
      await tap('Seguir editando');
      expect(find.text('AAA010101AAA'), findsOneWidget);
      await tap('Inicio');
      await tap('Descartar captura');
      await tap('Datos');
      expect(find.text('AAA010101AAA'), findsNothing);
      expect(
        find.text(kIsWeb ? 'Descargar CSV' : 'Cargar del SAT'),
        findsOneWidget,
      );
    },
  );
  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets(
      'Captura guiada en producción a $width px sin datos de ejemplo',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 860);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const MyApp());
        Future<void> tap(String label) async {
          final f = find.text(label).first;
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        await tap('Datos');
        await tap('Crear XML');
        expect(find.text('Datos JSON del comprobante'), findsNothing);
        expect(find.text('EJEMPLO LOCAL'), findsNothing);
        expect(find.text('Concepto 1'), findsOneWidget);
        final field = find.byKey(const ValueKey('eRFC'));
        await tester.ensureVisible(field);
        await tester.enterText(field, 'AAA010101AAA');
        await tester.pumpAndSettle();
        for (final item in {
          '0cantidad': '1.25',
          '0precio': '100.123456',
          '0descuento': '5.15',
        }.entries) {
          final amount = find.byKey(ValueKey(item.key));
          await tester.ensureVisible(amount);
          await tester.enterText(amount, item.value);
          await tester.pumpAndSettle();
        }
        await tap('Tratamiento de IVA');
        await tap('IVA 16 %');
        expect(find.textContaining('120.00432'), findsOneWidget);
        await tap('Retener ISR al 10 %');
        await tap('Retener IVA al 10.6667 %');
        expect(find.textContaining('ISR retenido'), findsOneWidget);
        expect(find.textContaining('IVA retenido'), findsOneWidget);
        await tap('Agregar concepto');
        expect(find.text('Concepto 2'), findsOneWidget);
        await tap('Editor avanzado JSON');
        expect(find.text('Datos JSON del comprobante'), findsOneWidget);
        await tap('Editor avanzado JSON');
        expect(find.text('AAA010101AAA'), findsOneWidget);
        await tap('Calcular y preparar borrador');
        expect(find.textContaining('Verifica RFC'), findsOneWidget);
        ScrollPosition dataScroll() =>
            Scrollable.of(tester.element(find.text('Crear XML'))).position;
        final previous = dataScroll();
        expect(previous.pixels, greaterThan(0));
        await tap('Cancelación');
        await tap('Descartar captura');
        expect(dataScroll(), isNot(same(previous)));
        expect(dataScroll().pixels, 0);
        await tap('Receptor');
        for (final (index, label) in [
          'RFC del receptor',
          'RFC del PAC remitente',
          'UUID | Respuesta',
        ].indexed) {
          final field = find.widgetWithText(TextField, label);
          await tester.ensureVisible(field);
          await tester.pumpAndSettle();
          await tester.tapAt(tester.getCenter(field));
          await tester.pumpAndSettle();
          final selected = tester.widget<EditableText>(
            find.descendant(of: field, matching: find.byType(EditableText)),
          );
          expect(selected.focusNode.hasFocus, isTrue, reason: label);
          tester.testTextInput.enterText('campo$index');
          await tester.pumpAndSettle();
          expect(selected.controller.text, 'campo$index');
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
