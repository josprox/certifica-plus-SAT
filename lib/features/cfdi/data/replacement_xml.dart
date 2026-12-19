import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../../core/validators/rules.dart';
import '../domain/cancellation.dart';
import '../domain/cfdi.dart';
import 'invoice_xml.dart';

class Replacement {
  const Replacement(this.original, this.substitute);
  final Cfdi original, substitute;

  String append(String issuer, String existing) {
    require(
      issuer.trim().isEmpty || issuer.trim().toUpperCase() == original.issuer,
      'El RFC capturado no coincide con el emisor de los XML.',
    );
    final row =
        '${original.uuid.toUpperCase()}|01|${substitute.uuid.toUpperCase()}';
    final combined = existing.trim().isEmpty
        ? row
        : '${existing.trimRight()}\n$row';
    cancellationDraft((
      issuer: original.issuer,
      rows: combined,
      withholding: false,
      date: DateTime.now(),
    ));
    return combined;
  }
}

({Cfdi invoice, Set<String> previous}) _read(Uint8List bytes) {
  final (:invoice, :root) = readInvoiceDocument(bytes);
  final ns = root.name.namespaceUri!;
  final previous = <String>{};
  for (final group in root.findElements('CfdiRelacionados', namespaceUri: ns)) {
    if (group.getAttribute('TipoRelacion') != '04') continue;
    final refs = group.findElements('CfdiRelacionado', namespaceUri: ns);
    require(refs.isNotEmpty, 'La relación 04 está vacía.');
    for (final ref in refs) {
      final uuid = (ref.getAttribute('UUID') ?? '').toUpperCase();
      require(
        RegExp(r'^[0-9A-F]{8}-(?:[0-9A-F]{4}-){3}[0-9A-F]{12}$')
                .hasMatch(uuid) &&
            uuid != invoice.uuid.toUpperCase() &&
            previous.add(uuid),
        'La relación 04 contiene un folio inválido, repetido o propio.',
      );
    }
  }
  return (invoice: invoice, previous: previous);
}

Replacement matchReplacement((Uint8List, Uint8List) files) {
  try {
    final a = _read(files.$1), b = _read(files.$2);
    require(
      a.invoice.issuer == b.invoice.issuer,
      'Los dos CFDI deben tener el mismo emisor.',
    );
    require(
      a.invoice.uuid.toUpperCase() != b.invoice.uuid.toUpperCase(),
      'Selecciona dos folios distintos.',
    );
    final first = a.previous.contains(b.invoice.uuid.toUpperCase());
    final second = b.previous.contains(a.invoice.uuid.toUpperCase());
    require(
      first || second,
      'Ningún XML identifica al otro como CFDI previo en una relación 04.',
    );
    require(
      first != second,
      'Ambos CFDI se sustituyen entre sí. Revisa los folios.',
    );
    return first
        ? Replacement(b.invoice, a.invoice)
        : Replacement(a.invoice, b.invoice);
  } on LookupFailure catch (e) {
    throw FormatException(e.message);
  }
}
