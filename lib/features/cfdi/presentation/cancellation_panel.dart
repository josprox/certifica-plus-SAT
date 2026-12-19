import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../shared/task_model.dart';
import '../../../shared/components.dart';
import '../../../shared/capture_guard.dart';
import '../../certifica/data/files.dart' as files;
import '../data/replacement_xml.dart';
import '../data/invoice_xml.dart';
import '../domain/demo_cancellation.dart';
import '../domain/cancellation.dart';
import '../domain/cancellation_receipt.dart';
import 'receiver_panel.dart';

CancellationReceipt _parseReceipt((ReceiptInput, bool) input) =>
    readCancellationReceipt(input.$1, withholding: input.$2);

class CancellationModel extends TaskModel {
  CancellationModel({this.sandbox = false});
  final bool sandbox;
  bool withholding = false;
  Replacement? pair;
  Future<void> compare(String issuer, String rows) => perform(() async {
    pair = null;
    final files = await FilePicker.pickFiles(
      dialogTitle: 'CFDI anterior y sustituto',
      type: FileType.custom,
      allowedExtensions: ['xml'],
    );
    if (!active || files.isEmpty) return;
    if (files.length != 2) {
      throw const FormatException('Selecciona juntos los dos XML.');
    }
    for (final file in files) {
      if ((await file.length() ?? 0) > maxInvoiceBytes) {
        throw const FormatException('Cada XML debe pesar como máximo 5 MB.');
      }
    }
    final data = await compute(matchReplacement, (
      await files.first.readAsBytes(),
      await files.last.readAsBytes(),
    ));
    data.append(issuer, rows);
    pair = data;
  });
  void dismissPair() {
    pair = null;
    update();
  }

  String? draft;
  CancellationReceipt? receipt;
  Future<void> loadReceipt({Uint8List? bytes}) => perform(() async {
    if (bytes == null) {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Acuse XML de cancelación',
      );
      if (file == null || !active) {
        return;
      }
      receipt = null;
      if ((await file.length() ?? 0) > maxReceiptBytes) {
        throw const FormatException('El acuse supera 5 MB.');
      }
      bytes = await file.readAsBytes();
    }
    receipt = null;
    receipt = await compute(_parseReceipt, (
      (xml: bytes!, draft: draft),
      withholding,
    ));
  });
  Future<void> exportReceipt(bool sandbox) => perform(
    () => files.save(
      '${sandbox ? "DEMO-" : ""}revision-acuse.txt',
      utf8.encode(receipt!.report()),
    ),
  );
  void clearReceipt() {
    receipt = null;
    error = null;
    update();
  }

  void reset() {
    pair = null;
    receipt = null;
    draft = null;
    error = null;
    update();
  }

  Future<void> generate(String issuer, String rows) => perform(() async {
    draft = null;
    receipt = null;
    final input = (
      issuer: issuer,
      rows: rows,
      withholding: withholding,
      date: DateTime.now(),
    );
    draft = sandbox
        ? await compute(demoCancellation, input)
        : await compute(cancellationDraft, input);
  });
  Future<void> save() => perform(
    () => files.save(
      sandbox
          ? (withholding
                ? 'DEMO-cancelacion-retenciones.xml'
                : 'DEMO-cancelacion-cfdi.xml')
          : 'borrador-cancelacion.xml',
      utf8.encode(draft!),
    ),
  );
}

class CancellationPanel extends StatefulWidget {
  const CancellationPanel(this.sandbox, {super.key});
  final bool sandbox;
  @override
  State<CancellationPanel> createState() => _CancellationPanelState();
}

class _CancellationPanelState extends State<CancellationPanel> {
  bool receiver = false;
  late final vm = CancellationModel(sandbox: widget.sandbox);
  final invoices = (
    rfc: TextEditingController(),
    rows: TextEditingController(),
  );
  final retentions = (
    rfc: TextEditingController(),
    rows: TextEditingController(),
  );
  TextEditingController get rfc =>
      vm.withholding ? retentions.rfc : invoices.rfc;
  TextEditingController get rows =>
      vm.withholding ? retentions.rows : invoices.rows;
  @override
  void dispose() {
    vm.dispose();
    for (final form in [invoices, retentions]) {
      form.rfc.dispose();
      form.rows.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Emisor'),
              selected: !receiver,
              onSelected: (_) => setState(() => receiver = false),
            ),
            ChoiceChip(
              label: const Text('Receptor'),
              selected: receiver,
              onSelected: (_) => setState(() => receiver = true),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Visibility(
          visible: receiver,
          maintainState: true,
          child: ReceiverPanel(widget.sandbox),
        ),
        if (!receiver) ...[
          Text('Preparar cancelación', style: context.type.titleLarge),
          const SizedBox(height: 10),
          Hint(
            widget.sandbox
                ? 'Simulación XMLDSig con certificado temporal sin validez fiscal. No se envía al SAT.'
                : 'Borrador local sin firma. Ningún comprobante se cancelará. Confirma el motivo y los requisitos en el portal oficial.',
          ),
          ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: vm.busy ? null : () => vm.loadReceipt(),
              icon: const Icon(Icons.file_open_outlined),
              label: Text(
                vm.withholding
                    ? 'Leer acuse XML del emisor'
                    : 'Leer acuse XML de CFDI',
              ),
            ),
            if (vm.withholding)
              const Text(
                'El formato Acuse no identifica el tipo de comprobante. Comprueba que los folios correspondan a retenciones.',
              ),
            Text(
              vm.draft == null
                  ? 'Abre un acuse guardado de hasta 5 MB. Para comparar folios, prepara primero el borrador.'
                  : 'Se compararán los UUID del acuse del emisor con este borrador.',
            ),
            if (vm.receipt case final receipt?)
              ReceiptReview(receipt, vm, widget.sandbox),
          ],
          if (vm.busy) const LinearProgressIndicator(),
          if (vm.error != null) Hint(vm.error!, error: true),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Comprobantes de retenciones'),
            value: vm.withholding,
            onChanged: vm.busy
                ? null
                : (v) {
                    vm.withholding = v;
                    vm.reset();
                  },
          ),
          if (!vm.withholding) ...[
            OutlinedButton.icon(
              onPressed: vm.busy ? null : () => vm.compare(rfc.text, rows.text),
              icon: const Icon(Icons.compare_arrows),
              label: const Text('Comparar dos XML para motivo 01'),
            ),
            const Text(
              'Selecciona juntos el CFDI anterior y el sustituto, en cualquier orden. Hasta 5 MB cada uno.',
            ),
            if (vm.pair case final pair?)
              ReplacementPreview(
                pair,
                dismiss: vm.busy ? null : vm.dismissPair,
                apply: vm.busy
                    ? null
                    : () {
                        rows.text = pair.append(rfc.text, rows.text);
                        rfc.text = pair.original.issuer;
                        CaptureScope.edit(context, rfc);
                        CaptureScope.edit(context, rows);
                        vm.reset();
                      },
              ),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: rfc,
            enabled: !vm.busy,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) {
              CaptureScope.edit(context, rfc);
              vm.reset();
            },
            decoration: const InputDecoration(
              labelText: 'RFC del emisor',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            '01 · Error con sustitución\n02 · Error sin sustitución\n03 · Operación no realizada\n04 · Operación nominativa de una factura global',
          ),
          const SizedBox(height: 10),
          const Text(
            'Una fila por folio. Separa con | o tabulaciones. Solo el motivo 01 requiere el folio del nuevo comprobante.',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: rows,
            enabled: !vm.busy,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) {
              CaptureScope.edit(context, rows);
              vm.reset();
            },
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'UUID | Motivo | UUID sustituto',
              border: OutlineInputBorder(),
            ),
          ),
          if (widget.sandbox)
            TextButton(
              onPressed: vm.busy
                  ? null
                  : () {
                      rfc.text = 'AAA010101AAA';
                      rows.text = '00000000-0000-4000-8000-000000000001|01|00000000-0000-4000-8000-000000000002';
                      vm.reset();
                    },
              child: const Text('Usar folios ficticios'),
            ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: vm.busy ? null : () => vm.generate(rfc.text, rows.text),
            child: Text(
              widget.sandbox
                  ? 'Firmar cancelación de prueba'
                  : 'Revisar y preparar borrador',
            ),
          ),
          if (vm.draft case final value?) ...[
            SelectableText(
              value.length > 1400 ? '${value.substring(0, 1400)}…' : value,
              maxLines: 8,
            ),
            OutlinedButton.icon(
              onPressed: vm.busy ? null : () => vm.save(),
              icon: const Icon(Icons.download),
              label: Text(
                widget.sandbox
                    ? 'Guardar cancelación de prueba'
                    : 'Guardar borrador XML sin firma',
              ),
            ),
          ],
        ],
      ],
    ),
  );
}

class ReceiptReview extends StatelessWidget {
  const ReceiptReview(this.data, this.vm, this.sandbox, {super.key});
  final CancellationReceipt data;
  final CancellationModel vm;
  final bool sandbox;
  @override
  Widget build(BuildContext context) {
    final rows = data.entries.values.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text(
          data.receiver ? 'Respuesta del receptor' : 'Acuse del emisor',
          style: context.type.titleMedium,
        ),
        SelectionArea(child: Text('${data.rfc} · ${data.date}')),
        Hint(
          '${data.signatureNotice} No se consultó el estado actual de los comprobantes.',
        ),
        Text(data.comparison),
        SizedBox(
          height: 160,
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final item = rows[i];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: SelectionArea(
                  child: Text(
                    '${item.code} · ${data.description(item)}\n${item.uuid} · ${data.match(item.uuid)}',
                  ),
                ),
              );
            },
          ),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: vm.busy ? null : () => vm.exportReceipt(sandbox),
              child: const Text('Guardar revisión completa'),
            ),
            TextButton(
              onPressed: vm.busy ? null : vm.clearReceipt,
              child: const Text('Quitar acuse'),
            ),
          ],
        ),
      ],
    );
  }
}

class ReplacementPreview extends StatelessWidget {
  const ReplacementPreview(
    this.pair, {
    required this.apply,
    required this.dismiss,
    super.key,
  });
  final Replacement pair;
  final VoidCallback? apply, dismiss;
  @override
  Widget build(BuildContext context) {
    final a = pair.original, b = pair.substitute;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text('Relación 04 encontrada', style: context.type.titleMedium),
        SelectableText(
          'Emisor · ${a.issuer}\nAnterior · ${a.uuid}\nSustituto · ${b.uuid}',
        ),
        if (a.recipient != b.recipient)
          const Hint(
            'Los RFC de los receptores son distintos. Verifica que el cambio sea intencional.',
            error: true,
          ),
        const Text(
          'Solo se compararon los datos de los archivos. Revisa los sellos y el estado de ambos CFDI por separado.',
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: apply,
              child: const Text('Agregar al borrador'),
            ),
            TextButton(
              onPressed: dismiss,
              child: const Text('Descartar comparación'),
            ),
          ],
        ),
      ],
    );
  }
}
