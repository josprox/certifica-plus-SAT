import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../shared/components.dart';
import '../../../shared/task_model.dart';
import '../../certifica/data/files.dart' as files;
import '../domain/chain.dart';
import '../domain/schema.dart';
import '../domain/draft.dart';

class AuditModel extends TaskModel {
  AuditModel(this.sandbox);
  final bool sandbox;
  Uint8List? _xml;
  AuditResult? result;
  List<String>? issues;
  String? name;
  Future<void> tryStamp() => perform(() async {
    if (!sandbox) {
      throw const FormatException('Activa Sandbox para simular el timbre.');
    }
    result = null;
    issues = null;
    name = null;
    _xml = null;
    final schema = Uint8List.sublistView(
      await rootBundle.load('assets/sat/schema.gz'),
    );
    final rules = await rootBundle.loadString('assets/sat/chains.json');
    final (xml, cert) = await compute(prepareStamp, (schema, rules));
    if (!active) return;
    final detected = await compute(validateSchema, (xml, schema));
    final refs = await rootBundle.loadString('assets/sat/issuers.json');
    final next = await compute(auditWithReferences, (xml, rules, cert, refs));
    if (!active) return;
    issues = detected;
    result = next;
    _xml = xml;
    name = 'Simulación con dos certificados temporales · sin validez fiscal';
  });
  Future<void> load({
    bool sample = false,
    bool authority = false,
  }) => perform(() async {
    Uint8List? cert;
    Uint8List xml;
    String label;
    if (authority) {
      cert = await files.choose('cer');
      if (cert == null || !active) return;
      xml = _xml!;
      label = name!;
    } else if (sample && sandbox) {
      xml = utf8.encode(
        await rootBundle.loadString('assets/sandbox/chain.xml'),
      );
      label = 'Ejemplo sin firma';
    } else {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Selecciona el comprobante XML',
      );
      if (file == null || !active) return;
      if ((await file.length() ?? 0) > 5242880) {
        throw const FormatException('Máximo 5 MB.');
      }
      xml = await file.readAsBytes();
      label = file.name;
    }
    result = null;
    issues = null;
    _xml = null;
    name = null;
    update();
    final asset = await rootBundle.load('assets/sat/schema.gz');
    issues = await compute(validateSchema, (xml, Uint8List.sublistView(asset)));
    if (!active) return;
    name = label;
    final rules = await rootBundle.loadString('assets/sat/chains.json');
    final refs = await rootBundle.loadString('assets/sat/issuers.json');
    final next = await compute(auditWithReferences, (xml, rules, cert, refs));
    if (!active) return;
    result = next;
    _xml = xml;
    name = label;
  });
  Future<void> save(String data, String file) => perform(
    () => files.save('${sandbox ? "DEMO-" : ""}$file.txt', utf8.encode(data)),
  );
}

class AuditPanel extends StatefulWidget {
  const AuditPanel(this.sandbox, {super.key});
  final bool sandbox;
  @override
  State<AuditPanel> createState() => _AuditPanelState();
}

class _AuditPanelState extends State<AuditPanel> {
  late final vm = AuditModel(widget.sandbox);
  @override
  void dispose() {
    vm.dispose();
    super.dispose();
  }

  Widget observation(String message) {
    if (message.contains('anterior al periodo') ||
        message.contains('posterior al periodo') ||
        message.contains('sin superposición') ||
        message.contains('difiere') ||
        message.contains('de prueba') ||
        message.contains('No se pudo')) {
      return Hint(message, error: true);
    }
    return Text(message);
  }

  Widget chain(String label, String value, String filename) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: Text(label),
    children: [
      SelectableText(
        value.length > 1500
            ? '${String.fromCharCodes(value.runes.take(1500))}…'
            : value,
      ),
      OutlinedButton.icon(
        onPressed: vm.busy ? null : () => vm.save(value, filename),
        icon: const Icon(Icons.download_outlined),
        label: const Text('Guardar cadena completa'),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Cadena original y sellos', style: context.type.titleLarge),
        const SizedBox(height: 8),
        const Text(
          'Revisa CFDI 3.3 o 4.0, retenciones 2.0 y timbres 1.1. El XML permanece en este dispositivo. Máximo 5 MB.',
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: vm.busy ? null : () => vm.load(),
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('Abrir XML'),
            ),
            if (widget.sandbox)
              OutlinedButton(
                onPressed: vm.busy ? null : () => vm.load(sample: true),
                child: const Text('Usar ejemplo'),
              ),
            if (widget.sandbox)
              OutlinedButton.icon(
                onPressed: vm.busy ? null : vm.tryStamp,
                icon: const Icon(Icons.verified_outlined),
                label: const Text('Simular ambos sellos'),
              ),
          ],
        ),
        if (vm.busy) const LinearProgressIndicator(),
        if (vm.error != null) Hint(vm.error!, error: true),
        if (vm.issues case final List<String> issues) ...[
          const Divider(height: 32),
          Text(vm.name!, style: context.type.titleMedium),
          const SizedBox(height: 10),
          if (issues.isEmpty)
            const Text(
              'Estructura y catálogos · Sin incidencias en las reglas locales',
            )
          else
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              initiallyExpanded: true,
              title: Text(
                'Estructura y catálogos · ${issues.length}${issues.length == 50 ? "+" : ""} observaciones',
              ),
              children: [
                for (final issue in issues.take(5))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText('• $issue'),
                  ),
                if (issues.length > 5)
                  TextButton(
                    onPressed: vm.busy
                        ? null
                        : () => vm.save(issues.join('\n'), 'observaciones'),
                    child: const Text('Guardar observaciones (hasta 50)'),
                  ),
              ],
            ),
          const SizedBox(height: 12),
        ],
        if (vm.result case final AuditResult r) ...[
          Text('Emisor · ${r.seal}'),
          for (final check in r.issuerChecks) observation(check),
          if (r.stamp != r.original)
            chain('Cadena original', r.original, 'cadena-original'),
          if (r.stamp case final String stamp) ...[
            Text('Timbre · ${r.stampSeal}'),
            for (final check in r.stampChecks) observation(check),
            if (r.serial != null) ...[
              SelectableText('Serie SAT · ${r.serial}'),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: vm.busy ? null : () => vm.load(authority: true),
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text('Verificar con certificado .cer'),
                ),
              ),
            ],
            chain('Cadena del timbre', stamp, 'cadena-timbre'),
          ] else
            const Text('Sin timbre fiscal digital'),
          const SizedBox(height: 12),
          const Hint(
            'Se usan raíces locales de referencia. Si la fecha no tiene zona, se considera el intervalo de UTC−5 a UTC−8. No se comprueban la confianza oficial en la raíz, revocación ni estado fiscal.',
          ),
        ],
      ],
    ),
  );
}
