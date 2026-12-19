import 'packages.dart';
import 'retention_figures.dart';

String worksheet(PackageIndex index) {
  final totals = <String, (int, BigInt)>{};
  final retained = <String, (int, BigInt, BigInt, BigInt, BigInt)>{};
  final excluded = <String>[];
  for (final id in index.ids) {
    final row = index.xml[id];
    if (row != null && row.detail != null) {
      final r = row.detail!;
      final outcome = index.outcome(id);
      if (outcome != 'Coincide' && outcome != 'Solo XML') {
        excluded.add('$id|$outcome');
        continue;
      }
      if (r.period.isEmpty ||
          r.key.isEmpty ||
          r.taxed == null ||
          r.exempt == null ||
          row.held == null) {
        excluded.add('$id|Retención · revisar periodo, clave o totales');
        continue;
      }
      final key = [
        r.period,
        row.issuer,
        row.receiver.isEmpty ? 'Extranjero · $id' : row.receiver,
        r.key,
        index.metadata[id]?.state ?? 'Sin metadatos',
      ].join('|');
      final old =
          retained[key] ??
          (0, BigInt.zero, BigInt.zero, BigInt.zero, BigInt.zero);
      retained[key] = (
        old.$1 + 1,
        old.$2 + row.units,
        old.$3 + r.taxed!,
        old.$4 + r.exempt!,
        old.$5 + row.held!,
      );
      continue;
    }
    if (row == null ||
        row.period.isEmpty ||
        row.currency.isEmpty ||
        row.documentType.isEmpty ||
        index.conflicts.contains(id) ||
        index.outcome(id) == 'Revisar datos') {
      excluded.add(
        '$id|${index.outcome(id)} · revisar periodo, tipo, moneda o coincidencia',
      );
      continue;
    }
    final status = index.metadata[id]?.state ?? 'Sin metadatos';
    for (final period in [row.period, row.period.substring(0, 4)]) {
      final key = [
        period,
        row.issuer,
        row.receiver,
        row.currency,
        row.documentType,
        status,
      ].join('|');
      final old = totals[key] ?? (0, BigInt.zero);
      totals[key] = (old.$1 + 1, old.$2 + row.units);
    }
  }
  final lines = [
    if (totals.isNotEmpty) 'Periodo de emisión|Emisor|Receptor|Moneda|Tipo|Estado según TXT|Cantidad|Suma de totales',
  ];
  for (final key in totals.keys.toList()..sort()) {
    final (count, amount) = totals[key]!;
    lines.add('$key|$count|${packageMoney(amount)}');
  }
  if (retained.isNotEmpty) {
    lines.addAll([
      if (lines.isNotEmpty) '',
      'Periodo de retención|Emisor|Receptor|Clave|Estado según TXT|Cantidad|Operación|Gravado|Exento|Retenido',
    ]);
    for (final key in retained.keys.toList()..sort()) {
      final (count, amount, taxed, exempt, held) = retained[key]!;
      lines.add(
        [
          key,
          '$count',
          ...[amount, taxed, exempt, held].map(packageMoney),
        ].join('|'),
      );
    }
  }
  if (excluded.isNotEmpty) {
    lines.addAll([
      if (lines.isNotEmpty) '',
      'UUID excluido|Revisión',
      ...excluded,
    ]);
  }
  return lines.join('\r\n');
}
