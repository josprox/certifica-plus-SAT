import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/app/app.dart';

void main() {
  const tooltip = 'Abrir Internet Explorer en about:blank';
  const channel = MethodChannel('certifica/windows_browser');
  testWidgets('El acceso COM solo está disponible en Windows', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.byTooltip(tooltip), findsNothing);
    expect(find.byTooltip('Maximizar'), findsNothing);
  });
  testWidgets(
    'La barra de Windows preserva el formulario al cancelar el cierre',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(const MyApp());
        for (final label in ['Minimizar', 'Maximizar', 'Cerrar']) {
          expect(tester.getSize(find.byTooltip(label)), const Size(46, 44));
        }
        await tester.tap(find.text('Generar e.firma'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('rfc')),
          'AAAA010101AA1',
        );
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pumpAndSettle();
        expect(find.text('¿Descartar los datos?'), findsOneWidget);
        await tester.tap(find.text('Volver'));
        await tester.pumpAndSettle();
        expect(find.text('AAAA010101AA1'), findsOneWidget);
        tester.view.physicalSize = const Size(600, 420);
        await tester.pumpAndSettle();
        expect(find.byTooltip('Maximizar'), findsOneWidget);
      } finally {
        tester.view.reset();
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
  testWidgets(
    'Windows abre una página en blanco sin enviar datos y maneja errores',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final messenger = tester.binding.defaultBinaryMessenger;
      try {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        final calls = <MethodCall>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (calls.length == 2) {
            throw PlatformException(code: 'ie_unavailable');
          }
          return null;
        });
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(tooltip));
        await tester.pumpAndSettle();
        expect(calls.single.method, 'openBlank');
        expect(calls.single.arguments, isNull);
        await tester.tap(find.byTooltip(tooltip));
        await tester.pumpAndSettle();
        expect(find.textContaining('Windows no pudo abrir'), findsOneWidget);
      } finally {
        messenger.setMockMethodCallHandler(channel, null);
        tester.view.reset();
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
