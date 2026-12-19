import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../shared/components.dart';
import '../../../shared/capture_guard.dart';
import '../../../shared/task_model.dart';
import '../../certifica/data/files.dart' as files;
import '../domain/draft.dart';
import 'guided_form.dart';

class DraftModel extends TaskModel {
  DraftModel(this.sandbox);
  final bool sandbox;
  String? xml;
  Future<void> create(String source) => perform(() async {
    xml = null;
    final schema = await rootBundle.load('assets/sat/schema.gz');
    final rules = await rootBundle.loadString('assets/sat/chains.json');
    xml = await compute(prepareDraft, (
      source,
      Uint8List.sublistView(schema),
      rules,
      sandbox,
    ));
  });
  Future<void> save() => perform(
    () => files.save(
      sandbox ? 'DEMO-firmado.xml' : 'borrador.xml',
      utf8.encode(xml!),
    ),
  );
  void clear() {
    xml = null;
    error = null;
    update();
  }
}

class DraftPanel extends StatefulWidget {
  const DraftPanel(this.sandbox, {super.key});
  final bool sandbox;
  @override
  State<DraftPanel> createState() => _DraftPanelState();
}

class _DraftPanelState extends State<DraftPanel> {
  late final vm = DraftModel(widget.sandbox);
  late bool advanced = widget.sandbox;
  late final input = TextEditingController(
    text: widget.sandbox ? draftExample : '',
  );
  @override
  void dispose() {
    vm.dispose();
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Borrador CFDI 4.0', style: context.type.titleLarge),
        const SizedBox(height: 10),
        Text(
          widget.sandbox
              ? 'Se usará un certificado de prueba autofirmado. La llave temporal se descarta al terminar. El archivo carece de validez fiscal.'
              : 'Prepara un XML sin certificado ni sello. Para emitir la factura tendrás que completar el timbrado con un proveedor autorizado.',
        ),
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Editor avanzado JSON'),
          value: advanced,
          onChanged: vm.busy
              ? null
              : (v) {
                  setState(() => advanced = v);
                  vm.clear();
                },
        ),
        Offstage(
          offstage: advanced,
          child: GuidedForm(
            busy: vm.busy,
            changed: vm.clear,
            create: vm.create,
          ),
        ),
        if (advanced) ...[
          const Text(
            'Escribe los atributos como texto y los nodos como objetos en orden de aparición. Para varios conceptos, usa una lista. No incluye complementos ni calcula importes.',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: input,
            readOnly: vm.busy,
            onChanged: (_) {
              CaptureScope.edit(context, input);
              vm.clear();
            },
            minLines: 6,
            maxLines: 14,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Datos JSON del comprobante',
              hintText: '{"Version":"4.0", …}',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: vm.busy ? null : () => vm.create(input.text),
            icon: const Icon(Icons.code),
            label: Text(
              widget.sandbox
                  ? 'Generar y verificar ejemplo firmado'
                  : 'Generar borrador XML',
            ),
          ),
        ],
        if (vm.busy) const LinearProgressIndicator(),
        if (vm.error != null) Hint(vm.error!, error: true),
        if (vm.xml case final String value) ...[
          const SizedBox(height: 14),
          SelectableText(value, maxLines: 6),
          OutlinedButton.icon(
            onPressed: vm.busy ? null : vm.save,
            icon: const Icon(Icons.download_outlined),
            label: const Text('Guardar XML'),
          ),
        ],
      ],
    ),
  );
}
