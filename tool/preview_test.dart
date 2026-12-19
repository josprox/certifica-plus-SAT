import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sat_certifica/app/app.dart';

void main() {
  testWidgets('Vista de referencia de los tres tamaños', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (family, path) in [
      ('Inter', 'assets/fonts/Inter.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      final loader = FontLoader(family)..addFont(rootBundle.load(path));
      await loader.load();
    }
    final key = GlobalKey();
    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('build/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
        image.dispose();
      });
    }

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.physicalSize = const Size(1400, 940);
      await tester.pumpWidget(RepaintBoundary(key: key, child: const MyApp()));
      await capture('desktop');
      await tester.tap(find.text('Renovar e.firma'));
      await capture('desktop-form');
      await tester.tap(find.byTooltip('Atrás (Alt + ←)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tema oscuro'));
      await capture('dark');
      await tester.tap(find.text('CFDI'));
      await capture('cfdi-desktop');
      await tester.tap(find.byKey(const ValueKey('cfdi-environment')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ejemplo vigente'));
      await capture('sandbox-desktop');
      await tester.tap(find.text('Datos'));
      await capture('data-desktop');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.physicalSize = const Size(900, 1000);
    await tester.pumpWidget(RepaintBoundary(key: key, child: const MyApp()));
    await tester.tap(find.byTooltip('Tema oscuro'));
    await capture('tablet');
    await tester.tap(find.byTooltip('Tema claro'));
    tester.view.physicalSize = const Size(390, 844);
    await capture('mobile');
    await tester.tap(find.text('Renovar e.firma'));
    await capture('form');
    await tester.tap(find.text('CFDI'));
    await capture('cfdi-mobile');
    await tester.tap(find.byKey(const ValueKey('cfdi-environment')));
    await capture('sandbox-mobile');
    await tester.tap(find.text('Datos'));
    await capture('data-mobile');
  });
}
