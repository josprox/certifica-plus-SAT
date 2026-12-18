import '../../../core/crypto/der.dart';

enum FlowType { alta, renovar, moral, sellos, enviar, revocar, satId }

typedef Branch = ({String name, String password, String confirmation});
typedef Outputs = Map<String, Bytes>;

class Job {
  final FlowType type;
  final String rfc,
      curp,
      representative,
      mail,
      password,
      confirmation,
      current,
      hint,
      secondHint;
  final Bytes? certificate, signer, privateKey;
  final List<Branch> branches;
  const Job(
    this.type, {
    this.rfc = '',
    this.curp = '',
    this.representative = '',
    this.mail = '',
    this.password = '',
    this.confirmation = '',
    this.current = '',
    this.hint = '',
    this.secondHint = '',
    this.certificate,
    this.signer,
    this.privateKey,
    this.branches = const [],
  });
  bool get first => type == FlowType.alta || type == FlowType.satId;
  bool get seals => type == FlowType.sellos;
  bool get legal => type == FlowType.moral;
}
