import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'package:zxing2/qrcode.dart';

const qrImageLimit = 8 * 1024 * 1024;
const _png = [137, 80, 78, 71, 13, 10, 26, 10];

String _readCode(img.Image image) {
  final w = image.width, h = image.height;
  final pixels = Int32List(w * h);
  for (final pixel in image) {
    final alpha = pixel.a.toInt();
    final white = 255 - alpha;
    final r = white + pixel.r.toInt() * alpha ~/ 255;
    final g = white + pixel.g.toInt() * alpha ~/ 255;
    final b = white + pixel.b.toInt() * alpha ~/ 255;
    pixels[pixel.y * w + pixel.x] = (r << 16) | (g << 8) | b;
  }
  final src = RGBLuminanceSource(w, h, pixels);
  String? text;
  for (final bin in [HybridBinarizer(src), GlobalHistogramBinarizer(src)]) {
    final bitmap = BinaryBitmap(bin);
    for (final hints in [
      DecodeHints()..put(DecodeHintType.tryHarder),
      DecodeHints()..put(DecodeHintType.pureBarcode),
    ]) {
      try {
        text = QRCodeReader().decode(bitmap, hints: hints).text;
        break;
      } catch (_) {
        continue;
      }
    }
    if (text != null) {
      break;
    }
  }
  if (text == null) {
    throw const FormatException(
      'No se pudo leer el QR. Recorta la imagen alrededor del código y conserva su borde blanco.',
    );
  }
  if (text.length > 512 || !text.startsWith('https://')) {
    throw const FormatException('El QR debe contener una liga HTTPS del SAT.');
  }
  return text;
}

String decodeQrImage(Uint8List bytes) {
  if (bytes.length < 8 ||
      bytes.length > qrImageLimit ||
      !(_png.asMap().entries.every((e) => bytes[e.key] == e.value) ||
          (bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255))) {
    throw const FormatException(
      'Selecciona una imagen PNG o JPEG de hasta 8 MB.',
    );
  }
  const maxPixels = 16000000;
  try {
    final jpeg = bytes.first == 255;
    final img.Decoder decoder = jpeg
        ? img.JpegDecoder(maxPixels: maxPixels)
        : img.PngDecoder(maxPixels: maxPixels);
    final info = decoder.startDecode(bytes);
    if (info == null || info.numFrames > 1) {
      throw const FormatException('Selecciona una imagen fija PNG o JPEG.');
    }
    final w = info.width, h = info.height;
    if (w < 32 || h < 32 || w > 8192 || h > 8192 || w * h > maxPixels) {
      throw const FormatException(
        'Recorta el QR. Se admiten imágenes de hasta 16 megapíxeles y 8192 píxeles por lado.',
      );
    }
    final longest = w > h ? w : h;
    final scale = longest >= 3600 ? 2 : 1;
    final frame = jpeg && scale > 1
        ? img.JpegDecoder(maxPixels: maxPixels, scale: scale).decode(bytes)
        : decoder.decodeFrame(0);
    if (frame == null) {
      throw const FormatException('No se pudo leer la imagen.');
    }
    final resized = longest > 1800
        ? img.copyResize(
            frame,
            width: w >= h ? 1800 : null,
            height: h > w ? 1800 : null,
          )
        : frame;
    return _readCode(resized.convert(format: img.Format.uint8, numChannels: 4));
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException(
      'No se pudo leer la imagen. Usa un PNG o JPEG del QR.',
    );
  }
}
