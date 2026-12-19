import 'dart:convert';
import 'dart:io';

import 'package:sat_certifica/features/trade/domain/vucem.dart';

Future<void> main(List<String> args) async {
  final service = args.contains("--cove")
      ? TradeService.document
      : args.isEmpty
      ? TradeService.acknowledgments
      : TradeService.values.byName(args.first);
  final contract = parseContract((
    service,
    File('assets/sat/${service.name}.wsdl').readAsBytesSync(),
  ));
  await for (final xml
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    try {
      final report = readReply((
        contract,
        utf8.encode(
          '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>$xml</s:Body></s:Envelope>',
        ),
      ));
      stdout.writeln(report.fault ? 'error' : 'ok');
    } on FormatException {
      stdout.writeln('invalid');
    }
  }
}
