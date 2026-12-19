import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

const sampleLink =
    'https://siat.sat.gob.mx/app/qr/faces/pages/mobile/validadorqr.jsf?D1=10&D2=1&D3=12345678901_AAA010101AAA';
Uint8List qrFixture(String text, {bool jpeg = false}) {
  final matrix = Encoder.encode(text, ErrorCorrectionLevel.m).matrix!;
  final pixels = img.Image(width: matrix.width + 8, height: matrix.height + 8);
  img.fill(pixels, color: img.ColorRgb8(255, 255, 255));
  for (int y = 0; y < matrix.height; y++) {
    for (int x = 0; x < matrix.width; x++) {
      if (matrix.get(x, y) == 1) {
        pixels.setPixelRgb(x + 4, y + 4, 0, 0, 0);
      }
    }
  }
  final scaled = img.copyResize(
    pixels,
    width: pixels.width * 6,
    interpolation: img.Interpolation.nearest,
  );
  return jpeg ? img.encodeJpg(scaled) : img.encodePng(scaled);
}

const invoiceLink =
    'https://verificacfdi.facturaelectronica.sat.gob.mx/default.aspx?id=11111111-1111-4111-8111-111111111111&re=AAA010101AAA&rr=XAXX010101000&tt=1160.000000&fe=AAAAAA==';
const withholdingLink =
    'https://prodretencionverificacion.clouda.sat.gob.mx/?id=11111111-1111-4111-8111-111111111111&re=AAA010101AAA&tt=100.00&fe=AAAAAA==&nr=TEST-34';
const withholdingXml = '''<r:Retenciones xmlns:r="http://www.sat.gob.mx/esquemas/retencionpago/2" Version="2.0" Sello="ABAAAAAA==">
<r:Emisor RfcE="AAA010101AAA"/>
<r:Receptor NacionalidadR="Extranjero"><r:Extranjero NumRegIdTribR="TEST-34"/></r:Receptor>
<r:Totales MontoTotOperacion="100"/>
<r:Complemento><t:TimbreFiscalDigital xmlns:t="http://www.sat.gob.mx/TimbreFiscalDigital" UUID="11111111-1111-4111-8111-111111111111" SelloCFD="ABAAAAAA=="/></r:Complemento>
</r:Retenciones>''';
void main() {
  File('build/retention.png').writeAsBytesSync(qrFixture(withholdingLink));
  File('build/retention.xml').writeAsStringSync(withholdingXml);
  File('build/invoice-qr.png').writeAsBytesSync(qrFixture(invoiceLink));
  File('build/invoice-mismatch.jpg').writeAsBytesSync(
    qrFixture(
      invoiceLink.replaceFirst('1160.000000', '1160.000001'),
      jpeg: true,
    ),
  );
  File('build/cif-qr.png').writeAsBytesSync(qrFixture(sampleLink));
  File('build/cif-other.png').writeAsBytesSync(
    qrFixture(sampleLink.replaceFirst('siat.sat.gob.mx', 'example.org')),
  );
}
