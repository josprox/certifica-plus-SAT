import 'dart:io';

import 'package:sat_certifica/features/cfdi/domain/demo_cancellation.dart';

Future<void> main() async {
  const id = '00000000-0000-4000-8000-000000000001';
  const second = '00000000-0000-4000-8000-000000000002';
  const last = '00000000-0000-4000-8000-000000000003';
  final date = DateTime(2026, 1, 1);
  for (final withholding in [false, true]) {
    final xml = await demoCancellation((
      issuer: 'A&A010101AAA',
      rows: '$id|01|$second\n$last|02',
      date: date,
      withholding: withholding,
    ));
    File('build/DEMO-cancelacion-${withholding ? 'retenciones' : 'cfdi'}.xml')
        .writeAsStringSync(xml);
  }
  final result = await demoReply((
    receiver: 'A&A010101AAA',
    pac: 'BBB010101AAA',
    date: date,
    rows: '$id|Aceptación\n$second|Rechazo',
  ));
  File('build/DEMO-respuesta-receptor.xml').writeAsStringSync(result.xml);
}
