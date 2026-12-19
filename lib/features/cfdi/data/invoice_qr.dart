import 'verifier_fields.dart';
import '../domain/cfdi.dart';

const _invalid = LookupFailure(
  'El QR no contiene los cinco datos del verificador de CFDI del SAT. Revisa el código o importa el XML.',
);
final _link = RegExp(
  r'^https://verificacfdi\.facturaelectronica\.sat\.gob\.mx/(?:default\.aspx)?\?',
  caseSensitive: false,
);
final _rfc = RegExp(r'^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}$');
final _uuid = RegExp(r'^[A-Fa-f0-9]{8}-(?:[A-Fa-f0-9]{4}-){3}[A-Fa-f0-9]{12}$');
final _total = RegExp(r'^[0-9]{1,18}(?:\.[0-9]{1,6})?$');
final _seal = RegExp(r'^[a-zA-Z0-9+/]{6,8}={0,2}$');

Cfdi readInvoiceLink(String text) {
  final Map<String, String> fields;
  try {
    fields = verifierFields(text, _link, {'re', 'rr', 'tt', 'id', 'fe'});
  } on FormatException {
    throw _invalid;
  }
  final issuer = fields['re'] ?? '',
      recipient = fields['rr'] ?? '',
      total = fields['tt'] ?? '',
      uuid = fields['id'] ?? '',
      seal = fields['fe'] ?? '';
  if (!_rfc.hasMatch(issuer) ||
      !_rfc.hasMatch(recipient) ||
      !_total.hasMatch(total) ||
      !_uuid.hasMatch(uuid) ||
      seal.length != 8 ||
      !_seal.hasMatch(seal)) {
    throw _invalid;
  }
  return Cfdi(issuer, recipient, total, uuid, seal);
}

List<String> invoiceDifferences(Cfdi a, Cfdi b) => [
  if (a.issuer != b.issuer) 'RFC del emisor',
  if (a.recipient != b.recipient) 'RFC del receptor',
  if (invoiceUnits(a.total) != invoiceUnits(b.total)) 'total',
  if (a.uuid.toUpperCase() != b.uuid.toUpperCase()) 'UUID',
  if (a.sealEnd != b.sealEnd) 'últimos caracteres del sello',
];
