import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'invoice_xml.dart';
import 'verifier_fields.dart';

final withholdingPortal = Uri.https(
  'prodretencionverificacion.clouda.sat.gob.mx',
  '/',
);
final _link = RegExp(
  r'^https://prodretencionverificacion\.clouda\.sat\.gob\.mx/\?',
  caseSensitive: false,
);
final _rfc = RegExp(r'^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}$');
final _uuid = RegExp(r'^[0-9A-F]{8}-(?:[0-9A-F]{4}-){3}[0-9A-F]{12}$');
final _amount = RegExp(r'^\d{1,18}(?:\.\d{1,6})?$');
final _seal = RegExp(r'^[A-Za-z0-9+/]{6,}={0,2}$');
final _foreign = RegExp(r'^[^&<>#|\x00-\x1f\x7f]{1,20}$');
const _invalid = FormatException(
  'Revisa el folio, el emisor, el receptor y el monto del comprobante de retenciones.',
);

class Withholding {
  final String uuid, issuer, total;
  final String? recipient, foreignId, sealEnd, version;
  final bool differentStamp;
  Withholding(
    String id,
    this.issuer,
    this.total,
    this.recipient,
    this.foreignId,
    this.sealEnd, {
    this.version,
    this.differentStamp = false,
  }) : uuid = id.toUpperCase() {
    if (!_uuid.hasMatch(uuid) ||
        !_rfc.hasMatch(issuer) ||
        !_amount.hasMatch(total) ||
        (recipient != null &&
            (!_rfc.hasMatch(recipient!) || foreignId != null)) ||
        (foreignId != null &&
            (!_foreign.hasMatch(foreignId!) || foreignId!.trim().isEmpty)) ||
        (sealEnd != null &&
            (sealEnd!.length != 8 || !_seal.hasMatch(sealEnd!)))) {
      throw _invalid;
    }
  }
  List<String> compare(Withholding other) => [
    if (uuid != other.uuid) 'UUID',
    if (issuer != other.issuer) 'RFC del emisor',
    if (recipient != other.recipient) 'RFC del receptor',
    if (foreignId != other.foreignId) 'registro extranjero',
    if (invoiceUnits(total) != invoiceUnits(other.total)) 'monto',
    if (sealEnd == null || other.sealEnd == null)
      'sello incompleto'
    else if (sealEnd != other.sealEnd)
      'sufijo del sello',
    if (differentStamp || other.differentStamp) 'sello del timbre',
  ];
}

Withholding readWithholdingLink(String text) {
  final q = verifierFields(text, _link, {'re', 'rr', 'nr', 'tt', 'fe', 'id'});
  return Withholding(
    q['id'] ?? '',
    q['re'] ?? '',
    q['tt'] ?? '',
    q['rr'],
    q['nr'],
    q['fe'] ?? '',
  );
}

Withholding readWithholdingXml(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > maxInvoiceBytes) {
    throw const FormatException('Elige un XML de retenciones de hasta 5 MB.');
  }
  try {
    final text = utf8.decode(bytes);
    if (text.contains('<!DOCTYPE') || text.contains('<!ENTITY')) {
      throw _invalid;
    }
    return withholdingFromRoot(XmlDocument.parse(text).rootElement);
  } catch (_) {
    throw const FormatException(
      'Selecciona un XML de retenciones 1.0 o 2.0 con un único timbre y datos de identificación válidos.',
    );
  }
}

Withholding withholdingFromRoot(XmlElement root) {
  final version = root.getAttribute('Version');
  final old = version == '1.0';
  final ns = 'http://www.sat.gob.mx/esquemas/retencionpago/${old ? '1' : '2'}';
  if ((!old && version != '2.0') ||
      root.name.local != 'Retenciones' ||
      root.name.namespaceUri != ns) {
    throw _invalid;
  }
  XmlElement child(String name) =>
      root.findElements(name, namespaceUri: ns).single;
  final stamp = child('Complemento')
      .findElements(
        'TimbreFiscalDigital',
        namespaceUri: 'http://www.sat.gob.mx/TimbreFiscalDigital',
      )
      .single;
  final receiver = child('Receptor');
  final person = receiver.childElements.single;
  final kind = person.name.local;
  final declared = receiver.getAttribute(
    old ? 'Nacionalidad' : 'NacionalidadR',
  );
  if (person.name.namespaceUri != ns ||
      !{'Nacional', 'Extranjero'}.contains(kind) ||
      (declared != null && declared != kind)) {
    throw _invalid;
  }
  final national = kind == 'Nacional';
  final rfc = national
      ? (person.getAttribute(old ? 'RFCRecep' : 'RfcR') ?? '').trim()
      : null;
  final foreign = national
      ? null
      : person.getAttribute(old ? 'NumRegIdTrib' : 'NumRegIdTribR')?.trim();
  final seal = (root.getAttribute('Sello') ?? '').trim();
  final signed = stamp.getAttribute(old ? 'selloCFD' : 'SelloCFD');
  if (seal.isNotEmpty && (seal.length < 8 || !_seal.hasMatch(seal))) {
    throw _invalid;
  }
  return Withholding(
    stamp.getAttribute('UUID') ?? '',
    (child('Emisor').getAttribute(old ? 'RFCEmisor' : 'RfcE') ?? '').trim(),
    (child(
              'Totales',
            ).getAttribute(old ? 'montoTotOperacion' : 'MontoTotOperacion') ??
            '')
        .trim(),
    rfc,
    foreign,
    seal.isEmpty ? null : seal.substring(seal.length - 8),
    version: version,
    differentStamp: seal.isNotEmpty && signed != null && signed != seal,
  );
}
