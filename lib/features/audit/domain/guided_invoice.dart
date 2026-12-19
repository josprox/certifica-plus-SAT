import 'dart:convert';

import '../../../core/validators/rules.dart';

enum Vat {
  standard('IVA 16 %', '0.160000'),
  zero('IVA 0 %', '0.000000'),
  exempt('Exento', null),
  outside('No objeto', null),
  onlyIsr('Solo retención de ISR al 10 %', null);

  const Vat(this.label, this.rate);
  final String label;
  final String? rate;
}

enum Withholding {
  isr('001', 'ISR', 100000, '10 %'),
  iva('002', 'IVA', 106667, '10.6667 %');

  const Withholding(this.code, this.nameLabel, this.rate, this.percent);
  final String code, nameLabel, percent;
  final int rate;
  String get encoded => '0.$rate';
  String get label => 'Retener $nameLabel al $percent';
}

// Keep millionths through each concept. Round only positive magnitudes.
final _scale = BigInt.from(1000000);
final _cent = BigInt.from(10000);
final _max = _scale * BigInt.from(10).pow(18);
BigInt _round(BigInt n, BigInt divisor) => (n + (divisor >> 1)) ~/ divisor;
BigInt _parse(String text, RegExp pattern, String message) {
  require(pattern.hasMatch(text), message);
  final p = text.split('.');
  return BigInt.parse(p.first + (p.length == 1 ? '' : p.last).padRight(6, '0'));
}

String _format(BigInt value, {bool money = false}) {
  final places = money ? 2 : 6;
  final digits = value.toString().padLeft(places + 1, '0');
  final position = digits.length - places;
  final fraction = digits
      .substring(position)
      .replaceFirst(RegExp(r'0+$'), '')
      .padRight(2, '0');
  return '${digits.substring(0, position)}.$fraction';
}

String _money(BigInt cents) => _format(cents, money: true);

typedef LineAmounts = ({
  BigInt amount,
  BigInt price,
  BigInt discount,
  BigInt net,
  BigInt tax,
  Map<Withholding, BigInt> retained,
});

class InvoiceLine {
  const InvoiceLine(
    this.product,
    this.unit,
    this.description,
    this.quantity,
    this.price,
    this.vat, {
    this.discount = '',
    this.withhold = const {},
  });
  final String product, unit, description, quantity, price, discount;
  final Vat? vat;
  final Set<Withholding> withhold;

  LineAmounts calculate() {
    final qty = _parse(
      quantity,
      RegExp(r'^\d{1,9}(\.\d{1,6})?$'),
      'Usa hasta nueve enteros y seis decimales en la cantidad.',
    );
    final unitPrice = _parse(
      price,
      RegExp(r'^\d{1,12}(\.\d{1,6})?$'),
      'Usa hasta doce enteros y seis decimales en el precio.',
    );
    final reduction = discount.isEmpty
        ? BigInt.zero
        : _parse(
            discount,
            RegExp(r'^\d{1,18}(\.\d{1,2})?$'),
            'Indica el descuento en pesos con hasta dos decimales.',
          );
    final amount = _round(qty * unitPrice, _scale);
    require(
      amount > BigInt.zero && amount < _max,
      'Verifica la cantidad y el precio. El importe debe ser positivo y caber en 18 enteros.',
    );
    require(
      reduction <= amount,
      'El descuento no puede superar el importe del concepto.',
    );
    final net = amount - reduction;
    require(
      vat == Vat.outside || net > BigInt.zero,
      'La base del traslado debe ser positiva. Revisa el descuento.',
    );
    require(
      withhold.isEmpty ||
          (vat != null && vat != Vat.outside && vat != Vat.onlyIsr),
      'Revisa las retenciones y el tratamiento del concepto.',
    );
    require(
      !withhold.contains(Withholding.iva) || vat == Vat.standard,
      'Esta retención de IVA requiere un traslado del 16 %.',
    );
    final selected = vat == Vat.onlyIsr ? {Withholding.isr} : withhold;
    final retained = {
      for (final w in Withholding.values)
        if (selected.contains(w)) w: _round(net * BigInt.from(w.rate), _scale),
    };
    require(
      retained.values.every((v) => v > BigInt.zero),
      'El importe retenido debe ser positivo.',
    );
    final tax = vat == Vat.standard
        ? _round(net * BigInt.from(16), BigInt.from(100))
        : BigInt.zero;
    return (
      amount: amount,
      price: unitPrice,
      discount: reduction,
      net: net,
      tax: tax,
      retained: retained,
    );
  }

  String get preview {
    final values = calculate();
    final extra = values.retained.entries
        .map((e) => '  ·  ${e.key.nameLabel} retenido \$${_format(e.value)}')
        .join();
    return 'Importe \$${_format(values.amount)}  ·  Neto \$${_format(values.net)}  ·  IVA \$${_format(values.tax)}$extra';
  }
}

typedef Party = ({String rfc, String name, String regime, String postal});
typedef PreparedInvoice = ({
  String json,
  String subtotal,
  String discount,
  String taxes,
  String retained,
  String total,
});
PreparedInvoice guidedInvoice({
  required Party issuer,
  required Party recipient,
  required String usage,
  required String method,
  required String payment,
  required List<InvoiceLine> items,
  required DateTime date,
}) {
  for (final party in [issuer, recipient]) {
    require(
      validRfc(party.rfc) && party.name.isNotEmpty,
      'Verifica RFC y nombre del emisor y del receptor.',
    );
    require(
      RegExp(r'^\d{5}$').hasMatch(party.postal) &&
          RegExp(r'^\d{3}$').hasMatch(party.regime),
      'Verifica los códigos postales y regímenes fiscales.',
    );
  }
  require(
    usage.isNotEmpty && {'PUE', 'PPD'}.contains(method),
    'Indica uso del CFDI y método de pago.',
  );
  require(
    method == 'PPD' || RegExp(r'^\d{2}$').hasMatch(payment) && payment != '99',
    'Indica la clave de forma de pago para PUE.',
  );
  require(items.isNotEmpty, 'Agrega un concepto.');
  final withheld = <Withholding, BigInt>{};
  final bases = <Vat, BigInt>{};
  final concepts = <Map<String, Object>>[];
  var gross = BigInt.zero, reductions = BigInt.zero, transferred = BigInt.zero;
  Map<String, String> transfer(
    Vat v,
    BigInt base,
    BigInt tax, {
    required bool global,
  }) => {
    'Base': global ? _money(_round(base, _cent)) : _format(base),
    'Impuesto': '002',
    'TipoFactor': v == Vat.exempt ? 'Exento' : 'Tasa',
    if (v.rate != null) ...{
      'TasaOCuota': v.rate!,
      'Importe': global ? _money(tax) : _format(tax),
    },
  };
  for (final (i, item) in items.indexed) {
    final v = item.vat;
    if (v == null) {
      throw const FormatException(
        'Selecciona el tratamiento de IVA de cada concepto.',
      );
    }
    require(
      item.product.isNotEmpty &&
          item.unit.isNotEmpty &&
          item.description.isNotEmpty,
      'Completa las claves y la descripción de cada concepto.',
    );
    final LineAmounts amounts;
    try {
      amounts = item.calculate();
    } on FormatException catch (e) {
      throw FormatException('Concepto ${i + 1} · ${e.message}');
    }
    gross += amounts.amount;
    reductions += amounts.discount;
    transferred += amounts.tax;
    for (final e in amounts.retained.entries) {
      withheld[e.key] = (withheld[e.key] ?? BigInt.zero) + e.value;
    }
    final hasTransfer = v != Vat.outside && v != Vat.onlyIsr;
    if (hasTransfer) bases[v] = (bases[v] ?? BigInt.zero) + amounts.net;
    concepts.add({
      'ClaveProdServ': item.product,
      'Cantidad': item.quantity,
      'ClaveUnidad': item.unit,
      'Descripcion': item.description,
      'ValorUnitario': _format(amounts.price),
      'Importe': _format(amounts.amount),
      if (amounts.discount > BigInt.zero)
        'Descuento': _format(amounts.discount),
      'ObjetoImp': v == Vat.outside ? '01' : '02',
      if (v != Vat.outside)
        'Impuestos': {
          if (hasTransfer)
            'Traslados': {
              'Traslado': transfer(v, amounts.net, amounts.tax, global: false),
            },
          if (amounts.retained.isNotEmpty)
            'Retenciones': {
              'Retencion': [
                for (final e in amounts.retained.entries)
                  {
                    'Base': _format(amounts.net),
                    'Impuesto': e.key.code,
                    'TipoFactor': 'Tasa',
                    'TasaOCuota': e.key.encoded,
                    'Importe': _format(e.value),
                  },
              ],
            },
        },
    });
  }
  final tax = _round(transferred, _cent);
  final subtotal = _round(gross, _cent);
  final discount = _round(reductions, _cent);
  final groups = {
    for (final w in Withholding.values)
      if (withheld.containsKey(w)) w: _round(withheld[w]!, _cent),
  };
  require(
    groups.values.every((v) => v > BigInt.zero),
    'Cada impuesto retenido debe sumar al menos un centavo.',
  );
  final retained = groups.values.fold(BigInt.zero, (a, b) => a + b);
  final total = subtotal - discount + tax - retained;
  require(
    subtotal > BigInt.zero && total > BigInt.zero,
    'El total de este borrador debe ser al menos un centavo.',
  );
  require(
    subtotal * _cent < _max && total * _cent < _max,
    'El comprobante supera 18 dígitos enteros.',
  );
  require(
    bases.values.every((base) => _round(base, _cent) > BigInt.zero),
    'La base agrupada de cada traslado debe ser al menos un centavo.',
  );
  final data = {
    'Version': '4.0',
    'Fecha': date.toIso8601String().split('.').first,
    'FormaPago': method == 'PPD' ? '99' : payment,
    'SubTotal': _money(subtotal),
    if (discount > BigInt.zero) 'Descuento': _money(discount),
    'Moneda': 'MXN',
    'Total': _money(total),
    'TipoDeComprobante': 'I',
    'Exportacion': '01',
    'MetodoPago': method,
    'LugarExpedicion': issuer.postal,
    'Emisor': {
      'Rfc': issuer.rfc,
      'Nombre': issuer.name,
      'RegimenFiscal': issuer.regime,
    },
    'Receptor': {
      'Rfc': recipient.rfc,
      'Nombre': recipient.name,
      'DomicilioFiscalReceptor': recipient.postal,
      'RegimenFiscalReceptor': recipient.regime,
      'UsoCFDI': usage,
    },
    'Conceptos': {'Concepto': concepts},
    if (bases.isNotEmpty || groups.isNotEmpty)
      'Impuestos': {
        if (groups.isNotEmpty) 'TotalImpuestosRetenidos': _money(retained),
        if (bases.keys.any((v) => v.rate != null))
          'TotalImpuestosTrasladados': _money(tax),
        if (groups.isNotEmpty)
          'Retenciones': {
            'Retencion': [
              for (final e in groups.entries)
                {'Impuesto': e.key.code, 'Importe': _money(e.value)},
            ],
          },
        if (bases.isNotEmpty)
          'Traslados': {
            'Traslado': [
              for (final e in bases.entries)
                transfer(
                  e.key,
                  e.value,
                  e.key == Vat.standard ? tax : BigInt.zero,
                  global: true,
                ),
            ],
          },
      },
  };
  return (
    json: jsonEncode(data),
    subtotal: _money(subtotal),
    discount: _money(discount),
    taxes: _money(tax),
    retained: _money(retained),
    total: _money(total),
  );
}
