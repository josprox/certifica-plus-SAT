import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/cfdi.dart';
import '../domain/environment.dart';
import '../data/invoice_xml.dart';
import '../data/invoice_qr.dart';
import '../../../shared/qr_image.dart';
import '../data/sat_lookup.dart';

Future<Cfdi?> pickInvoiceQr() async {
  final file = await FilePicker.pickFile(
    dialogTitle: 'Imagen del QR de la factura',
  );
  if (file == null) {
    return null;
  }
  if ((await file.length() ?? 0) > qrImageLimit) {
    throw const LookupFailure('La imagen supera 8 MB.');
  }
  try {
    return readInvoiceLink(await readQrImage(await file.readAsBytes()));
  } on FormatException catch (e) {
    throw LookupFailure(e.message);
  }
}

Future<Cfdi?> pickInvoice() async {
  final file = await FilePicker.pickFile(
    dialogTitle: 'Selecciona una factura XML',
  );
  if (file == null) return null;
  if (!file.name.toLowerCase().endsWith('.xml') ||
      (await file.length() ?? 0) > maxInvoiceBytes) {
    throw const LookupFailure('Selecciona un archivo .xml de hasta 5 MB.');
  }
  return compute(readInvoice, await file.readAsBytes());
}

Future<Receipt> replayExample(SandboxExample? example) async {
  if (example == null) {
    throw const LookupFailure('Selecciona un ejemplo de SW Sapien.');
  }
  return readReceipt(
    await rootBundle.loadString('assets/sandbox/${example.name}.xml'),
  );
}

class CfdiModel extends ChangeNotifier {
  CfdiModel({
    CfdiLookup? lookup,
    this.pick = pickInvoice,
    this.pickQr = pickInvoiceQr,
    this.environment = CfdiEnvironment.production,
  }) : _lookup = lookup ?? SatLookup(environment: environment);
  final CfdiEnvironment environment;
  SandboxExample? example;
  Timer? _timer;
  DateTime? checkedAt;
  bool get watching => _timer != null;
  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void watch(bool enabled) {
    _stop();
    if (enabled &&
        receipt != null &&
        receipt!.status != InvoiceStatus.cancelled &&
        !consulting &&
        !picking &&
        !replay &&
        !kIsWeb) {
      _timer = Timer.periodic(const Duration(days: 1), (t) {
        if (t.tick >= 3) _stop();
        if (t.tick <= 3 && !consulting && !picking) {
          consult(automatic: true);
        } else {
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  bool _offline = false;
  bool get replay =>
      environment == CfdiEnvironment.sandbox && (kIsWeb || _offline);
  void toggleReplay(bool value) {
    if (environment != CfdiEnvironment.sandbox ||
        consulting ||
        picking ||
        kIsWeb) {
      return;
    }
    _offline = value;
    clear();
  }

  void useExample(SandboxExample value) {
    if (environment != CfdiEnvironment.sandbox || consulting || picking) return;
    _revision++;
    _stop();
    checkedAt = null;
    fromQr = false;
    differences = null;
    example = value;
    invoice = value.invoice;
    receipt = null;
    error = null;
    notifyListeners();
  }

  final Future<Cfdi?> Function() pick, pickQr;
  bool fromQr = false;
  List<String>? differences;
  bool get conflict => differences?.isNotEmpty ?? false;
  final CfdiLookup _lookup;
  Cfdi? invoice;
  Receipt? receipt;
  String? error;
  bool picking = false, consulting = false;
  int _revision = 0;

  Future<void> select() => _select(false);
  Future<void> selectQr() => _select(true);
  Future<void> compare() => _select(!fromQr, compare: true);
  Future<void> _select(bool qr, {bool compare = false}) async {
    if (compare && (invoice == null || example != null)) {
      return;
    }
    if (picking || consulting || replay) return;
    final revision = ++_revision;
    _stop();
    picking = true;
    error = null;
    notifyListeners();
    try {
      final next = await (qr ? pickQr : pick)();
      if (_revision != revision || next == null) return;
      example = null;
      checkedAt = null;
      if (compare) {
        differences = invoiceDifferences(invoice!, next);
      } else {
        fromQr = qr;
        differences = null;
        invoice = next;
      }
      receipt = null;
    } catch (e) {
      if (_revision != revision) return;
      example = null;
      if (!compare) {
        invoice = null;
        fromQr = false;
        differences = null;
      } else if (!conflict) {
        differences = null;
      }
      checkedAt = null;
      receipt = null;
      error = e is LookupFailure ? e.message : 'No se pudo leer el archivo.';
    } finally {
      if (_revision == revision) {
        picking = false;
        notifyListeners();
      }
    }
  }

  Future<void> consult({bool automatic = false}) async {
    final current = invoice;
    if (current == null || consulting || picking || conflict) return;
    final revision = ++_revision;
    consulting = true;
    if (!automatic) {
      receipt = null;
      checkedAt = null;
    }
    error = null;
    notifyListeners();
    try {
      final answer = replay
          ? await replayExample(example)
          : await _lookup.consult(current);
      if (revision == _revision) {
        receipt = answer;
        checkedAt = DateTime.now();
        if (answer.status == InvoiceStatus.cancelled) _stop();
      }
    } catch (e) {
      if (revision == _revision) {
        _stop();
        error = e is LookupFailure
            ? e.message
            : 'No se pudo completar la consulta.';
      }
    } finally {
      if (revision == _revision) {
        consulting = false;
        notifyListeners();
      }
    }
  }

  void clear() {
    _stop();
    checkedAt = null;
    _revision++;
    example = null;
    fromQr = false;
    differences = null;
    invoice = null;
    receipt = null;
    error = null;
    consulting = picking = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _stop();
    _revision++;
    super.dispose();
  }
}
