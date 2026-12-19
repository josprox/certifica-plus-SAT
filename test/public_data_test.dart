import 'dart:convert';

import 'package:archive/archive.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sat_certifica/app/app.dart';
import 'package:sat_certifica/features/public_data/data/certificate_repository.dart';
import 'package:sat_certifica/features/cfdi/data/invoice_xml.dart';
import 'package:sat_certifica/features/public_data/data/resources.dart';
import 'package:sat_certifica/features/public_data/domain/batch.dart';
import 'package:sat_certifica/features/public_data/domain/lists.dart';
import 'package:sat_certifica/features/public_data/domain/simulation.dart';
import 'package:sat_certifica/features/public_data/presentation/data_model.dart';

void main() {
  test('El repositorio acepta solo series y no sigue redirecciones', () async {
    const id = '00001000000504465028';
    expect(
      certificateUri(id).toString(),
      'https://rdc.sat.gob.mx/rccf/000010/000005/04/46/50/00001000000504465028.cer',
    );
    expect(() => certificateUri('../malformed'), throwsFormatException);
    final mock = MockClient((request) async {
      expect(request.followRedirects, isFalse);
      expect(request.url, certificateUri(id));
      return http.Response('', 302);
    });
    await expectLater(
      fetchCertificate(id, factory: () => mock),
      throwsFormatException,
    );
    final model = DataModel(true);
    await model.retrieve(id);
    expect(model.error, contains('Producción'));
    model.dispose();
  });

  test('CSV con comas, comillas dobles, CRLF, campos multilínea y RFC repetido', () {
    const csv =
        'Actualización al 30 de noviembre de 2026\r\nNo,RFC,Nombre,Situación del contribuyente\r\n1,AAA010101AAA,"A, ""B""\r\nC",Presunto\r\n2,AAA010101AAA,D,Desvirtuado\r\n3,XXXXXXXXXXXX,D,Otro';
    for (final data in [utf8.encode(csv), latin1.encode(csv)]) {
      final index = indexPublication(data);
      expect(index.skipped, 1);
      expect(index.date, '30 de noviembre de 2026');
      expect(
        index.search('aaa010101aaa').single,
        contains('Presunto, Desvirtuado'),
      );
      expect(
        index.search('XAXX010101000').single,
        contains('Sin coincidencia'),
      );
      expect(() => index.search('!'), throwsFormatException);
    }
    expect(
      () => indexPublication(utf8.encode('<html>')),
      throwsFormatException,
    );
  });

  test(
    'Recursos con rutas fijas sin identificación ni redirecciones',
    () async {
      for (final item in SatResource.values) {
        final files = PublicFiles(
          factory: () => MockClient((req) async {
            expect(req.url.scheme, 'https');
            expect(req.url.query, isEmpty);
            expect(req.headers.containsKey('authorization'), isFalse);
            expect(req.followRedirects, isFalse);
            expect(req.method, 'GET');
            return http.Response('<html>error</html>', 200);
          }),
        );
        await expectLater(files.download(item), throwsFormatException);
      }
    },
  );

  test('RFC masivo normaliza, numera y valida el límite', () {
    String batch(String text) => prepareBatch(text, diot: false);
    expect(
      batch('aaa010101aaa\nXAXX010101000'),
      '1|AAA010101AAA\r\n2|XAXX010101000',
    );
    expect(
      batch('AAA010101AAA\tMi nombre\t01000'),
      '1|AAA010101AAA|Mi nombre|01000',
    );
    expect(() => batch('AAA010101AAA|Nombre|123'), throwsFormatException);
    expect(() => batch('AAA010101AAA\n' * 5001), throwsFormatException);
  });

  test('DIOT conserva 54 columnas y revisa formatos', () {
    final row = List.filled(54, '')
      ..[0] = '04'
      ..[1] = '02'
      ..[2] = 'AAA010101AAA'
      ..[11] = '25000'
      ..[21] = '4000'
      ..[53] = '01';
    String batch() => prepareBatch(row.join('\t'), diot: true);
    expect(batch(), row.join('|'));
    expect(
      prepareBatch(
        '02|AAA010101AAA|25000||4000|||||01',
        diot: true,
        domestic: true,
      ),
      row.join('|'),
    );
    expect(
      () => prepareBatch('${row.join('|')}|', diot: true),
      throwsFormatException,
    );
    row[11] = '1.5';
    expect(batch, throwsFormatException);
    row[11] = '1';
    row[53] = '';
    expect(batch, throwsFormatException);
  });

  test('Paquetes locales de ejemplo y bloqueo fuera de Sandbox', () async {
    final model = DataModel(false);
    await model.nextDownload();
    expect(model.error, isNotNull);
    expect(model.demo.stage, DownloadStage.ready);
    model.dispose();
    for (final retention in [false, true]) {
      final demo = DownloadDemo()..withholding = retention;
      expect(demo.buildZip, throwsStateError);
      demo.advance();
      demo.advance();
      demo.advance();
      final archive = ZipDecoder().decodeBytes(demo.buildZip());
      expect(archive.length, 2);
      for (final file in archive) {
        expect(utf8.decode(file.content), contains('SIN VALIDEZ FISCAL'));
        if (!retention) expect(readInvoice(file.content).uuid, isNotEmpty);
      }
    }
  });

  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('Datos públicos y simulación local a $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 820);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MyApp());
      Future<void> tap(String label) async {
        final target = find.text(label).first;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Datos');
      expect(find.text('Cargar del SAT'), findsOneWidget);
      await tap('Revisar XML');
      expect(find.text('Usar ejemplo'), findsNothing);
      expect(find.text('Abrir XML'), findsOneWidget);
      await tap('Descarga masiva');
      expect(find.text('Solicitar ejemplo'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('cfdi-environment')));
      await tester.pumpAndSettle();
      await tap('Descarga masiva');
      await tap('Revisar XML');
      expect(find.text('Usar ejemplo'), findsOneWidget);
      await tap('Descarga masiva');
      await tap('Solicitar ejemplo');
      await tap('Consultar avance');
      await tap('Verificar paquete');
      expect(find.text('Guardar ZIP de prueba'), findsOneWidget);
      for (final label in [
        'RFC masivo',
        'Constancia',
        'SUA',
        'Cancelación',
        'VUCEM',
        'Crear XML',
        'DIOT',
        'Certificados',
        'Esquemas',
        'Listados SAT',
      ]) {
        await tap(label);
      }
      expect(find.text('Cargar ejemplo'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
