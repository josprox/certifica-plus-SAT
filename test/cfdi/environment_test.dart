import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sat_certifica/app/app.dart';
import 'package:sat_certifica/features/cfdi/data/sat_lookup.dart';
import 'package:sat_certifica/features/cfdi/domain/cfdi.dart';
import 'package:sat_certifica/features/cfdi/domain/environment.dart';
import 'package:sat_certifica/features/cfdi/presentation/cfdi_model.dart';
import 'package:sat_certifica/features/cfdi/presentation/cfdi_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const toggle = ValueKey('cfdi-environment');
  const sandbox = CfdiEnvironment.sandbox;
  test('La reproducción local nunca consulta al proveedor ni conserva el folio al cambiar', () async {
    var calls = 0;
    final model = CfdiModel(
      environment: sandbox,
      lookup: SatLookup(
        environment: sandbox,
        clientFactory: () {
          calls++;
          throw StateError('Sin red');
        },
      ),
    );
    model.toggleReplay(true);
    model.useExample(SandboxExample.cancelled);
    await model.consult();
    expect(model.receipt?.status, InvoiceStatus.cancelled);
    expect(calls, 0);
    model.toggleReplay(false);
    expect(model.invoice, isNull);
    expect(model.receipt, isNull);
    model.dispose();
  });
  for (final item in SandboxExample.values) {
    test('SW Sapien y reproducción web coinciden para ${item.name}', () async {
      final xml = await rootBundle.loadString(
        'assets/sandbox/${item.name}.xml',
      );
      final requests = <http.Request>[];
      final api = SatLookup(
        environment: sandbox,
        clientFactory: () => MockClient((request) async {
          requests.add(request);
          return http.Response.bytes(utf8.encode(xml), 200);
        }),
      );
      final model = CfdiModel(lookup: api, environment: sandbox);
      model.useExample(item);
      expect(requests, isEmpty);
      await model.consult();
      expect(
        requests.single.url.toString(),
        'https://api.test.sw.com.mx/ConsultaCFDIService.svc',
      );
      expect(requests.single.followRedirects, isFalse);
      expect(requests.single.headers.containsKey('authorization'), isFalse);
      expect(requests.single.body, contains(item.invoice.uuid));
      expect(
        model.receipt!.status,
        item == SandboxExample.current
            ? InvoiceStatus.current
            : InvoiceStatus.cancelled,
      );
      final replay = await replayExample(item);
      expect(replay.status, model.receipt!.status);
      expect(replay.cancellable, model.receipt!.cancellable);
      model.clear();
      expect(model.example, isNull);
      model.dispose();
    });
  }
  test('Un fallo de sandbox nunca redirige a producción', () async {
    final hosts = <String>[];
    final api = SatLookup(
      environment: sandbox,
      clientFactory: () => MockClient((r) async {
        hosts.add(r.url.host);
        return http.Response(
          '',
          302,
          headers: {'location': CfdiEnvironment.production.endpoint.toString()},
        );
      }),
    );
    await expectLater(
      api.consult(SandboxExample.current.invoice),
      throwsA(isA<LookupFailure>()),
    );
    expect(hosts, ['api.test.sw.com.mx']);
    final model = CfdiModel();
    model.useExample(SandboxExample.current);
    expect(model.invoice, isNull);
    model.dispose();
  });
  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('Inicio y reinicio en producción, sesión y limpieza a $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 820);
      addTearDown(tester.view.reset);
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final control = find.byKey(toggle);
      await tester.pumpWidget(const MyApp());
      expect(tester.widget<Switch>(control).value, isFalse);
      await tap(control);
      expect(tester.widget<Switch>(control).value, isTrue);
      await tap(find.text('CFDI'));
      await tap(find.text('Ejemplo vigente'));
      expect(find.text(SandboxExample.current.invoice.uuid), findsOneWidget);
      await tap(control);
      await tap(find.text('Volver'));
      expect(find.text(SandboxExample.current.invoice.uuid), findsOneWidget);
      await tap(control);
      await tap(find.text('Usar producción'));
      expect(find.text(SandboxExample.current.invoice.uuid), findsNothing);
      expect(find.textContaining('Producción · SAT'), findsOneWidget);
      await tap(control);
      expect(find.text(SandboxExample.current.invoice.uuid), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(const MyApp());
      expect(tester.widget<Switch>(control).value, isFalse);
    });
  }
  testWidgets('Un XML propio requiere confirmación antes de enviarse a SW', (
    tester,
  ) async {
    final recorded = await tester.runAsync(
      () => rootBundle.loadString('assets/sandbox/cancelled.xml'),
    );
    var calls = 0;
    final api = SatLookup(
      environment: sandbox,
      clientFactory: () => MockClient((r) async {
        calls++;
        return http.Response.bytes(utf8.encode(recorded!), 200);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CfdiPage(
            environment: sandbox,
            createModel: () => CfdiModel(
              environment: sandbox,
              lookup: api,
              pick: () async => SandboxExample.cancelled.invoice,
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('Seleccionar XML');
    await tap('Consultar en SW Sapien');
    await tap('Volver');
    expect(calls, 0);
    await tap('Consultar en SW Sapien');
    await tap('Enviar a SW Sapien');
    expect(calls, 1);
    expect(find.text('Cancelado'), findsOneWidget);
    expect(find.text('Respuesta del SAT'), findsNothing);
  });
}
