import 'dart:convert';
import 'dart:io';

import 'package:sat_certifica/features/audit/domain/guided_invoice.dart';
import 'package:sat_certifica/features/audit/domain/draft.dart';

Future<void> main() async {
  final schema = File('assets/sat/schema.gz').readAsBytesSync();
  await for (final line
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final items = jsonDecode(line) as List;
    final invoice = guidedInvoice(
      issuer: (
        rfc: 'AAA010101AAA',
        name: 'DEMO LOCAL',
        postal: '01000',
        regime: '601',
      ),
      recipient: (
        rfc: 'BBB010101BB1',
        name: 'OTRA DEMO',
        postal: '01000',
        regime: '601',
      ),
      usage: 'G03',
      method: 'PPD',
      payment: '',
      date: DateTime(2025, 1, 1),
      items: [
        for (final i in items)
          InvoiceLine(
            '10101702',
            'E48',
            'Ejemplo',
            i[0],
            i[1],
            Vat.values.byName(i[2]),
            discount: i[3],
            withhold: {for (final w in i[4]) Withholding.values.byName(w)},
          ),
      ],
    );
    final xml = buildDraft((invoice.json, schema, '', false));
    stdout.writeln(jsonEncode(xml));
  }
}
