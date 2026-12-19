import 'dart:typed_data';

import '../../../shared/qr_image.dart';
import '../domain/csf.dart';

const cifImageLimit = qrImageLimit;
Future<CifReference> readCifImage(Uint8List bytes) async =>
    CifReference.parse(await readQrImage(bytes));
