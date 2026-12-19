import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sat_certifica/features/public_data/data/cif_image.dart';
import 'package:sat_certifica/features/public_data/presentation/csf_panel.dart';

import '../tool/qr_fixture.dart' as fixtures;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Redimensiona capturas y respeta el giro del QR', () async {
    final qr = img.decodePng(fixtures.qrFixture(fixtures.sampleLink))!;
    final photo = img.copyResize(
      img.copyRotate(qr, angle: 90),
      width: 1900,
      interpolation: img.Interpolation.nearest,
    );
    final value = await readCifImage(img.encodePng(photo));
    expect(value.id, '12345678901');
    expect(value.rfc, 'AAA010101AAA');
  });
  test('Rechaza una imagen que excede la dimensión máxima', () async {
    final raw = img.encodePng(img.Image(width: 8193, height: 32));
    await expectLater(readCifImage(raw), throwsFormatException);
  });
  for (final jpeg in [false, true]) {
    test('QR local con formato JPEG = $jpeg', () async {
      final vm = CsfModel(false);
      addTearDown(vm.dispose);
      await vm.scan(bytes: fixtures.qrFixture(fixtures.sampleLink, jpeg: jpeg));
      expect(vm.error, isNull);
      expect(vm.ref!.uri.toString(), fixtures.sampleLink);
      await vm.scan(bytes: fixtures.qrFixture('https://example.org/'));
      expect(vm.ref, isNull);
      expect(vm.error, isNotNull);
    });
  }
  test('No abre contenido arbitrario, sin HTTPS ni otros documentos', () async {
    for (final value in [
      '12345678901_AAA010101AAA',
      'http://example.org',
      '${fixtures.sampleLink}&D3=otro',
    ]) {
      await expectLater(
        readCifImage(fixtures.qrFixture(value)),
        throwsFormatException,
      );
    }
    await expectLater(readCifImage(Uint8List(20)), throwsFormatException);
    await expectLater(
      readCifImage(Uint8List(cifImageLimit + 1)),
      throwsFormatException,
    );
  });
}
