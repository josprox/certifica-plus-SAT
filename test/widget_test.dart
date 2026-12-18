import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/app/app.dart';
import 'package:sat_certifica/features/certifica/presentation/catalog.dart';

void main() {
  for (final width in [360, 768, 900, 1440]) {
    testWidgets('Navegación y trámites a $width px', (tester) async {
      tester.view.physicalSize = Size(width.toDouble(), 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      expect(
        find.byType(NavigationBar),
        width < 840 ? findsOneWidget : findsNothing,
      );
      for (final option in procedures) {
        final item = find.text(option.title);
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(find.byType(AppBar), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Tema oscuro'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tema claro'), findsOneWidget);
    });
  }
  testWidgets('Contraer el menú conserva la página abierta', (tester) async {
    tester.view.physicalSize = const Size(1350, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Ayuda'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Contraer menú'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Expandir menú'), findsOneWidget);
    expect(find.text('Sitios oficiales'), findsOneWidget);
  });
  testWidgets('Volver conserva datos y salir pide confirmación', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Generar e.firma'));
    await tester.pumpAndSettle();
    for (final (id, value) in [
      ('rfc', 'AAAA010101AA1'),
      ('curp', 'AAAA010101HDFBBB01'),
      ('mail', 'demo@example.org'),
    ]) {
      await tester.enterText(find.byKey(ValueKey(id)), value);
    }
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Protege tu llave'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('AAAA010101AA1'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los datos?'), findsOneWidget);
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(find.text('Generar e.firma'), findsOneWidget);
  });
  testWidgets('Búsqueda y navegación al verificador', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Ver todos'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'renovacion con sat id');
    await tester.pumpAndSettle();
    expect(find.text('Renovación con SAT ID'), findsOneWidget);
    expect(find.text('Sellos digitales'), findsNothing);
    await tester.tap(find.text('Verificar'));
    await tester.pumpAndSettle();
    expect(find.text('.sdg'), findsOneWidget);
  });
}
