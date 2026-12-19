import 'dart:io';

import 'package:sat_certifica/features/trade/domain/vucem.dart';
import 'package:sat_certifica/features/trade/data/contract_client.dart';

Future<void> main() async {
  await Future.wait(
    TradeService.values.map((s) async {
      try {
        final result = await const ContractClient().fetch(s);
        stdout.writeln(
          '${s.title} · ${result.operations.map((o) => o.name).join(", ")} · dirección alternativa ${result.alternateAddress}',
        );
      } catch (e) {
        stderr.writeln('${s.title} · $e');
        exitCode = 1;
      }
    }),
  );
}
