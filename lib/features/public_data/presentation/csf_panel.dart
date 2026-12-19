import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../shared/components.dart';
import '../../../shared/capture_guard.dart';
import '../../../shared/task_model.dart';
import '../domain/csf.dart';
import '../data/cif_image.dart';

class CsfModel extends TaskModel {
  CsfModel(this.sandbox);
  final bool sandbox;
  CifReference? ref;
  List<(String, String)> rows = [];
  void reset() {
    ref = null;
    error = null;
    rows = [];
    update();
  }

  Future<void> inspect(String value) => perform(() async {
    ref = null;
    rows = [];
    ref = CifReference.parse(value);
  });
  Future<void> scan({Uint8List? bytes}) => perform(() async {
    if (bytes == null) {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Imagen del QR de la constancia',
      );
      if (file == null || !active) {
        return;
      }
      reset();
      if ((await file.length() ?? 0) > cifImageLimit) {
        throw const FormatException('Máximo 8 MB.');
      }
      bytes = await file.readAsBytes();
    }
    reset();
    ref = await readCifImage(bytes!);
  });
  Future<void> open() => perform(() async {
    if (sandbox || ref == null) {
      throw const FormatException('La consulta externa requiere producción.');
    }
    if (ref!.id == '00000000000') {
      throw const FormatException('El idCIF de ejemplo no se puede consultar.');
    }
    if (!await launchUrl(ref!.uri, mode: LaunchMode.externalApplication)) {
      throw const FormatException('No se pudo abrir el portal.');
    }
  });
  Future<void> load() => perform(() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Página HTML del validador SIAT',
    );
    if (file == null || !active) return;
    reset();
    if ((await file.length() ?? 0) > 2097152) {
      throw const FormatException('Máximo 2 MB.');
    }
    rows = await compute(readCsf, await file.readAsBytes());
  });
}

class CsfPanel extends StatefulWidget {
  const CsfPanel(this.sandbox, {super.key});
  final bool sandbox;
  @override
  State<CsfPanel> createState() => _CsfPanelState();
}

class _CsfPanelState extends State<CsfPanel> {
  late final vm = CsfModel(widget.sandbox);
  final input = TextEditingController();
  @override
  void dispose() {
    input.dispose();
    vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Cédula de identificación fiscal', style: context.type.titleLarge),
        const SizedBox(height: 10),
        const Text(
          'Abre una imagen del QR en PNG o JPEG de hasta 8 MB. La imagen se procesa en este dispositivo. También puedes pegar la liga o escribir idCIF_RFC.',
        ),
        const SizedBox(height: 14),
        if (input.text.isEmpty)
          OutlinedButton.icon(
            onPressed: vm.busy
                ? null
                : () async {
                    await vm.scan();
                    if (!context.mounted || vm.ref == null) {
                      return;
                    }
                    input.text = vm.ref!.uri.toString();
                    CaptureScope.edit(context, input);
                    vm.update();
                  },
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Leer QR de una imagen'),
          )
        else
          TextButton(
            onPressed: vm.busy
                ? null
                : () {
                    input.clear();
                    CaptureScope.edit(context, input);
                    vm.reset();
                  },
            child: const Text('Limpiar captura'),
          ),
        const SizedBox(height: 10),
        TextField(
          controller: input,
          enabled: !vm.busy,
          onChanged: (_) {
            CaptureScope.edit(context, input);
            vm.reset();
          },
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'Liga del QR o idCIF_RFC',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: vm.busy ? null : () => vm.inspect(input.text),
          child: const Text('Revisar destino'),
        ),
        if (widget.sandbox)
          TextButton(
            onPressed: vm.busy
                ? null
                : () {
                    input.text = '00000000000_AAA010101AAA';
                    vm.inspect(input.text);
                  },
            child: const Text('Mostrar ejemplo ficticio'),
          ),
        if (vm.ref case final ref?) ...[
          const SizedBox(height: 14),
          SelectionArea(
            child: Text(
              'RFC · ${ref.rfc}\nidCIF · ${ref.id}\nPortal · ${ref.uri.host}',
            ),
          ),
          if (!widget.sandbox) ...[
            const Text(
              'Al abrir el portal se enviarán el RFC y el idCIF al SAT desde tu navegador.',
            ),
            OutlinedButton(
              onPressed: vm.busy ? null : vm.open,
              child: const Text('Abrir validador del SAT'),
            ),
          ],
        ],
        const Divider(height: 30),
        const Text(
          'Si guardaste el resultado del validador en HTML, puedes leer sus campos aquí. El archivo local no acredita autenticidad ni sustituye a la constancia.',
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: vm.busy
              ? null
              : () async {
                  await vm.load();
                  if (context.mounted && vm.rows.isNotEmpty) {
                    input.clear();
                    CaptureScope.edit(context, input);
                    vm.update();
                  }
                },
          child: const Text('Leer HTML guardado'),
        ),
        if (!widget.sandbox) ...[
          const Divider(height: 30),
          const Text(
            'Trámites en el portal oficial. Si se requiere identificación, se realiza en el navegador. La app no envía los datos que capturaste.',
          ),
          for (final page in const {
            'https://www.sat.gob.mx/portal/public/tramites/constancia-de-situacion-fiscal/':
                'Constancia de situación fiscal',
            'https://www.sat.gob.mx/portal/public/tramites/opinion-del-cumplimiento/':
                'Opinión del cumplimiento 32-D',
            'https://ptsc32d.clouda.sat.gob.mx/ConsultaPublico':
                'Consulta pública 32-D por RFC o CURP',
          }.entries)
            TextButton.icon(
              onPressed: vm.busy
                  ? null
                  : () => vm.perform(() async {
                      if (!await launchUrl(
                        Uri.parse(page.key),
                        mode: LaunchMode.externalApplication,
                      )) {
                        throw const FormatException('No se pudo abrir el SAT.');
                      }
                    }),
              label: Text(page.value),
              icon: const Icon(Icons.open_in_new),
            ),
        ],
        if (vm.error != null) Hint(vm.error!, error: true),
        if (vm.busy) const LinearProgressIndicator(),
        for (final row in vm.rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: SelectableText('${row.$1} · ${row.$2}'),
          ),
      ],
    ),
  );
}
