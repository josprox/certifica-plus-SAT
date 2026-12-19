import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_certifica/features/public_data/domain/packages.dart';
import 'package:sat_certifica/features/public_data/domain/simulation.dart';
import 'package:sat_certifica/features/public_data/presentation/data_model.dart';
import 'package:sat_certifica/features/certifica/application/bundle.dart';

void main() {
  test(
    'Recuperación abre solo el portal vacío y se bloquea en sandbox',
    () async {
      expect(
        DataModel.recoveryPortal.toString(),
        'https://portalsat.plataforma.sat.gob.mx/RecuperacionDeCertificados/faces/consultaCertificados.xhtml',
      );
      final vm = DataModel(true);
      addTearDown(vm.dispose);
      await vm.openRecovery();
      expect(vm.error, contains('Producción'));
    },
  );
  for (final withholding in [false, true]) {
    test(
      'Integración local de paquetes y metadatos. Retenciones $withholding',
      () async {
        final vm = DataModel(true);
        vm.demo.withholding = withholding;
        for (int i = 0; i < 3; i++) {
          await vm.nextDownload();
        }
        await vm.importPackage(sample: true);
        expect(vm.error, isNull);
        expect(vm.packages.xml.length, 2);
        final uuid = vm.packages.ids.first;
        expect(vm.packages.outcome(uuid), 'Solo XML');
        await vm.importPackage(sample: true, metadata: true);
        expect(vm.error, isNull);
        expect(vm.packages.outcome(uuid), 'Coincide');
        expect(vm.packages.report(), contains('Cancelado'));
        await vm.importPackage(sample: true);
        expect(vm.packages.duplicates, 2);
        vm.clearPackages();
        expect(vm.packages.length, 0);
        vm.dispose();
      },
    );
  }
  test('Diferencias de importe, duplicados y precisión de seis decimales', () {
    final demo = DownloadDemo()
      ..advance()
      ..advance()
      ..advance();
    final txt = utf8.decode(demo.exampleMetadata());
    PackageIndex meta(String total) => readPackage((
      'x.txt',
      utf8.encode(txt.replaceFirst('10000.00', total)),
    ));
    final index = meta('10000.000000');
    final id = index.ids.first;
    expect(index.outcome(id), 'Solo metadatos');
    index.merge(readPackage(('a.zip', demo.buildZip())));
    expect(index.outcome(id), 'Coincide');
    final other = meta('10000.000001');
    other.merge(readPackage(('a.zip', demo.buildZip())));
    expect(other.outcome(id), 'Revisar datos');
    index.merge(other);
    expect(index.outcome(id), 'Duplicado con diferencias');
  });
  test(
    'Falla el lote completo sin admitir archivos anidados ni rutas externas',
    () {
      final good = DownloadDemo().exampleMetadata();
      for (final name in ['../a.txt', 'sub.zip', 'x.key', 'a.xml', 'a.txt']) {
        final zip = bundle({'valid.txt': good, name: utf8.encode('invalid')});
        expect(() => readPackage(('x.zip', zip)), throwsFormatException);
      }
      expect(() => readPackage(('bad.zip', good)), throwsFormatException);
      expect(
        () => readPackage(('bad.txt', utf8.encode('Uuid~Monto\n1~2'))),
        throwsFormatException,
      );
    },
  );
}
