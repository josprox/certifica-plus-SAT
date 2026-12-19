import 'package:flutter/foundation.dart';

import 'qr_decoder.dart';
export 'qr_decoder.dart' show qrImageLimit;

Future<String> readQrImage(Uint8List bytes) => compute(decodeQrImage, bytes);
