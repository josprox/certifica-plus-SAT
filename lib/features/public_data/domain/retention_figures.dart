import 'package:xml/xml.dart';

final _amount = RegExp(r'^\d{1,18}(\.\d{1,6})?$');

BigInt packageUnits(String amount) {
  if (!_amount.hasMatch(amount)) {
    throw const FormatException(
      'Importe inválido. Usa hasta 18 enteros y seis decimales.',
    );
  }
  final parts = amount.split('.');
  return BigInt.parse(
    parts.first + (parts.length == 1 ? '' : parts.last).padRight(6, '0'),
  );
}

String packageMoney(BigInt units) {
  final s = units.toString().padLeft(7, '0');
  return '${s.substring(0, s.length - 6)}.${s.substring(s.length - 6)}';
}

// A retention can cover multiple months. Never assign its amount to just
// the issue month or split it across months without supporting information.
typedef RetentionDetail = ({
  String period,
  String key,
  BigInt? taxed,
  BigInt? exempt,
  String? foreignId,
});
({RetentionDetail detail, BigInt? held}) retentionFigures(
  XmlElement root,
  String? foreignId,
) {
  final old = root.getAttribute('Version') == '1.0';
  final ns = root.name.namespaceUri;
  final totals = root.findElements('Totales', namespaceUri: ns).single;
  BigInt? amount(String suffix) {
    final raw = totals.getAttribute('${old ? "m" : "M"}ontoTot$suffix');
    return raw == null ? null : packageUnits(raw.trim());
  }

  final periods = root.findElements('Periodo', namespaceUri: ns);
  if (periods.length > 1) {
    throw const FormatException('Periodo de retención duplicado.');
  }
  final period = periods.firstOrNull;
  final year = period?.getAttribute(old ? 'Ejerc' : 'Ejercicio') ?? '';
  int month(String name) {
    final val = period?.getAttribute(name) ?? '';
    return RegExp(r'^[0-9]{1,2}$').hasMatch(val) ? int.parse(val) : 0;
  }

  final first = month('MesIni'), last = month('MesFin');
  final valid =
      RegExp(r'^[1-9][0-9]{3}$').hasMatch(year) &&
      first > 0 &&
      last >= first &&
      last <= 12;
  final key = root.getAttribute('CveRetenc') ?? '';
  return (
    held: amount('Ret'),
    detail: (
      period: valid
          ? '$year-${first.toString().padLeft(2, "0")} a $year-${last.toString().padLeft(2, "0")}'
          : '',
      key: RegExp(r'^[0-9]{2}$').hasMatch(key) ? key : '',
      taxed: amount('Grav'),
      exempt: amount('Exent'),
      foreignId: foreignId,
    ),
  );
}
