import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../audit/domain/chain.dart';
import 'packages.dart';

const _cfdi = 'http://www.sat.gob.mx/cfd/4';
const _rep = 'http://www.sat.gob.mx/Pagos20';
final _scale = BigInt.from(1000000);
BigInt _amount(String? s) {
  if (s == null || !RegExp(r'^\d{1,18}(\.\d{1,6})?$').hasMatch(s)) {
    throw const FormatException('Base o importe de IVA ausente o inválido.');
  }
  final p = s.split('.');
  return BigInt.parse(p.first + (p.length == 2 ? p.last : '').padRight(6, '0'));
}

// DIOT 2025 (Finanzas CDMX, p. 3): exact half pesos round down,
// once per provider and column, after adding all exact millionths.
String _pesos(BigInt n) {
  final whole = n ~/ _scale;
  final twice = (n % _scale) * BigInt.two;
  return (twice > _scale ? whole + BigInt.one : whole).toString();
}

class DiotSummary {
  final String receiver, month, rows;
  final int providers, pue, rep, ppd;
  const DiotSummary(
    this.receiver,
    this.month,
    this.rows,
    this.providers,
    this.pue,
    this.rep,
    this.ppd,
  );
}

DiotSummary summarizeDiot((String, Uint8List) input) {
  final totals = <String, Map<int, BigInt>>{};
  String? receiver, month;
  int pue = 0, rep = 0, ppd = 0;
  void period(String? date) {
    if (date == null ||
        date.length < 10 ||
        DateTime.tryParse(date.substring(0, 10))
                ?.toIso8601String()
                .substring(0, 10) !=
            date.substring(0, 10)) {
      throw const FormatException('Fecha de emisión o pago inválida.');
    }
    month ??= date.substring(0, 7);
    if (month != date.substring(0, 7)) {
      throw const FormatException(
        'Separa los comprobantes por mes de emisión PUE o de pago REP.',
      );
    }
  }

  final index = readPackage(
    input,
    onInvoice: (bytes) {
      final root = readFiscalXml(bytes);
      if (root.name.namespaceUri != _cfdi) {
        throw const FormatException(
          'Selecciona únicamente CFDI 4.0 recibidos.',
        );
      }
      XmlElement child(XmlElement e, String name, [String ns = _cfdi]) =>
          e.findElements(name, namespaceUri: ns).single;
      final issuer = child(root, 'Emisor').getAttribute('Rfc')!;
      final recipient = child(root, 'Receptor').getAttribute('Rfc')!;
      receiver ??= recipient;
      if (receiver != recipient) {
        throw const FormatException('No mezcles distintos receptores.');
      }
      if (issuer == 'XEXX010101000' || issuer == 'XAXX010101000') {
        throw const FormatException(
          'Se requieren proveedores nacionales identificados.',
        );
      }
      final type = root.getAttribute('TipoDeComprobante');
      final method = root.getAttribute('MetodoPago');
      if (type == 'I' && method == 'PPD') {
        ppd++;
        return;
      }
      final values = totals.putIfAbsent(issuer, () => {});
      var seen = false;
      void add(int field, String? raw) {
        seen = true;
        values[field] = (values[field] ?? BigInt.zero) + _amount(raw);
      }

      if (type == 'P') {
        final payments = child(child(root, 'Complemento'), 'Pagos', _rep);
        final dates = payments.findElements('Pago', namespaceUri: _rep);
        if (dates.isEmpty) {
          throw const FormatException('Falta el detalle del pago.');
        }
        for (final p in dates) {
          period(p.getAttribute('FechaPago'));
        }
        final t = child(payments, 'Totales', _rep);
        if (t.getAttribute('TotalTrasladosBaseIVA8') != null) {
          throw const FormatException(
            'Revisa por separado las operaciones fronterizas al 8 %.',
          );
        }
        const fields = {
          12: 'TotalTrasladosBaseIVA16',
          50: 'TotalTrasladosBaseIVAExento',
          51: 'TotalTrasladosBaseIVA0',
          48: 'TotalRetencionesIVA',
        };
        for (final item in fields.entries) {
          final v = t.getAttribute(item.value);
          if (v != null) add(item.key, v);
        }
        rep++;
      } else if (type == 'I' &&
          method == 'PUE' &&
          root.getAttribute('Moneda') == 'MXN') {
        period(root.getAttribute('Fecha'));
        final taxes = child(root, 'Impuestos');
        for (final section in taxes.findElements(
          'Traslados',
          namespaceUri: _cfdi,
        )) {
          for (final line in section.findElements(
            'Traslado',
            namespaceUri: _cfdi,
          )) {
            if (line.getAttribute('Impuesto') != '002') continue;
            final factor = line.getAttribute('TipoFactor');
            if (factor == 'Exento') {
              add(50, line.getAttribute('Base'));
              continue;
            }
            final rate = _amount(line.getAttribute('TasaOCuota'));
            if (factor != 'Tasa' ||
                (rate != BigInt.zero && rate != BigInt.from(160000))) {
              throw const FormatException(
                'Revisa por separado las tasas distintas del 16 % o 0 %.',
              );
            }
            add(rate == BigInt.zero ? 51 : 12, line.getAttribute('Base'));
          }
        }
        for (final section in taxes.findElements(
          'Retenciones',
          namespaceUri: _cfdi,
        )) {
          for (final line in section.findElements(
            'Retencion',
            namespaceUri: _cfdi,
          )) {
            if (line.getAttribute('Impuesto') == '002') {
              add(48, line.getAttribute('Importe'));
            }
          }
        }
        pue++;
      } else {
        throw const FormatException(
          'Esta captura admite ingresos PUE en MXN y REP 2.0. Separa notas de crédito y otros comprobantes.',
        );
      }
      if (!seen) {
        throw const FormatException(
          'Hay documentos sin datos de IVA que requieren captura manual.',
        );
      }
    },
  );
  if (index.xml.length != pue + rep + ppd) {
    throw const FormatException(
      'Hay UUID repetidos. Elimina duplicados antes de sumar.',
    );
  }
  if (totals.isEmpty) {
    throw const FormatException(
      'No hay pagos. Agrega los REP de las facturas PPD.',
    );
  }
  final rows = <String>[];
  for (final issuer in totals.keys.toList()..sort()) {
    final row = List.filled(54, '')
      ..[0] = '04'
      ..[2] = issuer;
    for (final field in totals[issuer]!.entries) {
      row[field.key - 1] = _pesos(field.value);
    }
    rows.add(row.join('|'));
  }
  return DiotSummary(
    receiver!,
    month!,
    rows.join('\r\n'),
    rows.length,
    pue,
    rep,
    ppd,
  );
}
