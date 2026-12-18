import '../../../core/crypto/certifica.dart';
import '../../../core/crypto/der.dart';
import '../../../core/crypto/verify.dart';
import '../../../shared/task_model.dart';
import '../application/bundle.dart';
import '../application/generate.dart';
import '../data/services.dart';
import '../domain/request.dart';

enum Attachment { owner, representative, key }

enum Stage { identity, secrets, results }

class RequestModel extends TaskModel {
  RequestModel(this.type, {this.services = const LocalServices()});
  final FlowType type;
  final LocalServices services;
  Stage stage = Stage.identity;
  bool canResume = false;
  final _fields = <String, String>{};
  final _branches = [0];
  List<int> get branches => List.unmodifiable(_branches);
  int _next = 1;
  Certificate? owner, rep;
  Bytes? _key;
  Outputs? result;
  String? inspection;
  bool authorized = false;
  bool get hasKey => _key != null;
  bool get seals => type == FlowType.sellos;
  bool get legal => type == FlowType.moral;
  bool get satId => type == FlowType.satId;
  bool get first => type == FlowType.alta || satId;
  bool get dirty =>
      _fields.values.any((v) => v.isNotEmpty) ||
      owner != null ||
      rep != null ||
      authorized ||
      hasKey ||
      result != null;
  String value(String id) => _fields[id] ?? '';
  void setValue(String id, String text) {
    final wasDirty = dirty;
    _fields[id] = text;
    if (error != null || wasDirty != dirty) {
      error = null;
      update();
    }
  }

  void authorize(bool value) {
    authorized = value;
    error = null;
    update();
  }

  void addBranch() {
    if (_branches.length < 30) {
      _branches.add(_next++);
      update();
    }
  }

  void removeBranch(int id) {
    if (_branches.length <= 1) return;
    _branches.remove(id);
    for (final prefix in ['name', 'pwd', 'confirm']) {
      _fields.remove('$prefix$id');
    }
    update();
  }

  Future<void> pick(Attachment slot) => perform(() async {
    final data = await services.choose(slot == Attachment.key ? 'key' : 'cer');
    if (data == null || !active) return;
    switch (slot) {
      case Attachment.key:
        _key = data;
      case Attachment.representative:
        rep = Certificate(data);
      case Attachment.owner:
        final cert = Certificate(data);
        owner = cert;
        _fields['mail'] = cert.subject[email] ?? '';
    }
  });
  Job _request() => Job(
    type,
    rfc: value('rfc').trim().toUpperCase(),
    curp: value('curp').trim().toUpperCase(),
    representative: value('rep').trim().toUpperCase(),
    mail: value('mail').trim(),
    certificate: owner?.raw,
    signer: rep?.raw,
    privateKey: _key,
    current: value('old'),
    password: value('pwd'),
    confirmation: value('confirm'),
    hint: value('hint').trim(),
    secondHint: value('hint2').trim(),
    branches: [
      for (final i in branches)
        (
          name: value('name$i').trim(),
          password: value('pwd$i'),
          confirmation: value('confirm$i'),
        ),
    ],
  );
  Future<void> advance() => perform(() async {
    final job = _request();
    if (stage == Stage.identity) {
      if (satId && !authorized) {
        throw const FormatException(
          'Primero necesitas la autorización de SAT ID.',
        );
      }
      await services.validate(job);
      if (!active) return;
      canResume = false;
      stage = Stage.secrets;
      return;
    }
    if (stage != Stage.secrets) return;
    job.validateSecrets();
    final output = await services.generate(job);
    if (!active) return;
    result = output;
    _clear();
    stage = Stage.results;
  });
  void back() {
    if (stage == Stage.secrets && !busy) {
      canResume = true;
      stage = Stage.identity;
      error = null;
      update();
    }
  }

  Future<void> inspect() => perform(() async {
    inspection = null;
    final data = await services.choose('ren');
    if (data != null && active) inspection = inspectRenewal(data);
  });
  Future<void> open(Portal site) => perform(() => services.open(site));
  Future<void> save([String? file]) => perform(
    () => file == null
        ? services.save('Certifica_${type.name}.zip', bundle(result!))
        : services.save(file, result![file]!),
  );
  void _clear() {
    _fields.clear();
    _key = null;
    owner = null;
    rep = null;
  }

  @override
  void dispose() {
    _clear();
    result = null;
    super.dispose();
  }
}
