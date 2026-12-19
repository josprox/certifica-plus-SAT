class Cfdi {
  const Cfdi(this.issuer, this.recipient, this.total, this.uuid, this.sealEnd);
  final String issuer, recipient, total, uuid, sealEnd;
}

enum InvoiceStatus {
  current('Vigente'),
  cancelled('Cancelado'),
  missing('No encontrado');

  const InvoiceStatus(this.label);
  final String label;
}

class Receipt {
  const Receipt(
    this.status, {
    this.cancellable = '',
    this.cancellation = '',
    this.efos = '',
  });
  final InvoiceStatus status;
  final String cancellable, cancellation, efos;
}

abstract interface class CfdiLookup {
  Future<Receipt> consult(Cfdi invoice);
}

class LookupFailure implements Exception {
  const LookupFailure(this.message);
  final String message;
}
