import 'dart:io';

import 'package:sat_certifica/features/cfdi/domain/cancellation_receipt.dart';

void main(List<String> args) {
  for (final file in Directory(args.single).listSync().whereType<File>()) {
    final receipt = readCancellationReceipt((
      xml: file.readAsBytesSync(),
      draft: null,
    ));
    if (!receipt.signatureNotice.startsWith('HMAC-SHA512 declarado')) {
      throw StateError('Método de firma inesperado');
    }
    for (final item in receipt.entries.values) {
      stdout.writeln(
        [
          receipt.rfc,
          receipt.date,
          item.uuid,
          item.code,
          item.answer,
        ].join('|'),
      );
    }
  }
}
