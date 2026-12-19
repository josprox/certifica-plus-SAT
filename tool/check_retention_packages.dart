import 'dart:convert';
import 'dart:io';

import 'package:sat_certifica/features/public_data/domain/packages.dart';
import 'package:sat_certifica/features/public_data/domain/worksheets.dart';

Future<void> main() async {
  await for (final line
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final input = jsonDecode(line) as List;
    try {
      final data = readPackage(('r.xml', base64Decode(input[0] as String)));
      final id = data.ids.single;
      data.merge(readPackage(('m.txt', utf8.encode(input[1] as String))));
      final status = data.outcome(id);
      final summary = worksheet(data);
      if (status == 'Coincide' && !summary.contains(input[2] as String)) {
        stdout.writeln('wrong-summary');
      } else {
        stdout.writeln(status);
      }
    } on FormatException {
      stdout.writeln('invalid');
    }
  }
}
