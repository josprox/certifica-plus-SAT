import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/task_model.dart';
import '../../../shared/components.dart';
import '../../../shared/capture_guard.dart';
import '../../certifica/data/files.dart' as files;
import '../domain/demo_cancellation.dart';
import '../domain/receiver_reply.dart';

class ReceiverModel extends TaskModel {
  ReceiverModel({this.sandbox = false});
  final bool sandbox;
  ReplyDraft? reply;
  void reset() {
    reply = null;
    error = null;
    update();
  }

  Future<void> generate(ReplyInput input) => perform(() async {
    reply = null;
    reply = sandbox
        ? await compute(demoReply, input)
        : await compute(receiverReply, input);
  });
  Future<void> save() => perform(
    () => files.save(
      sandbox
          ? 'DEMO-respuesta-receptor.xml'
          : 'borrador-respuesta-receptor.xml',
      utf8.encode(reply!.xml),
    ),
  );
}

class ReceiverPanel extends StatefulWidget {
  const ReceiverPanel(this.sandbox, {super.key});
  final bool sandbox;
  @override
  State<ReceiverPanel> createState() => _ReceiverPanelState();
}

class _ReceiverPanelState extends State<ReceiverPanel> {
  late final vm = ReceiverModel(sandbox: widget.sandbox);
  final receiver = TextEditingController(),
      pac = TextEditingController(),
      rows = TextEditingController();
  @override
  void dispose() {
    receiver.dispose();
    pac.dispose();
    rows.dispose();
    vm.dispose();
    super.dispose();
  }

  Widget field(
    TextEditingController controller,
    String label, {
    bool multi = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: TextField(
      controller: controller,
      enabled: !vm.busy,
      autocorrect: false,
      enableSuggestions: false,
      minLines: multi ? 3 : 1,
      maxLines: multi ? 7 : 1,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) {
        CaptureScope.edit(context, controller);
        vm.reset();
      },
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Hint(
          widget.sandbox
              ? 'Firma temporal de prueba sin validez fiscal. No se envía al SAT.'
              : 'Borrador local sin firma. No acepta ni rechaza solicitudes ante el SAT.',
        ),
        if (widget.sandbox)
          TextButton(
            onPressed: vm.busy
                ? null
                : () {
                    receiver.text = 'AAA010101AAA';
                    pac.text = 'BBB010101AAA';
                    rows.text = '00000000-0000-4000-8000-000000000001|Aceptación\n00000000-0000-4000-8000-000000000002|Rechazo';
                    vm.reset();
                  },
            child: const Text('Usar respuestas ficticias'),
          ),
        field(receiver, 'RFC del receptor'),
        field(pac, 'RFC del PAC remitente'),
        const SizedBox(height: 12),
        const Text(
          'Indica tu decisión para cada solicitud. Escribe un UUID por línea seguido de | y la palabra Aceptación o Rechazo.',
        ),
        field(rows, 'UUID | Respuesta', multi: true),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: vm.busy
              ? null
              : () => vm.generate((
                  receiver: receiver.text,
                  pac: pac.text,
                  rows: rows.text,
                  date: DateTime.now(),
                )),
          child: Text(
            widget.sandbox
                ? 'Firmar respuesta de prueba'
                : 'Revisar respuestas',
          ),
        ),
        if (vm.busy) const LinearProgressIndicator(),
        if (vm.error != null) Hint(vm.error!, error: true),
        if (vm.reply case final reply?) ...[
          Text(
            'Aceptaciones · ${reply.accepted}     Rechazos · ${reply.rejected}',
          ),
          SelectionArea(
            child: Text(
              reply.xml.length > 1400
                  ? '${reply.xml.substring(0, 1400)}…'
                  : reply.xml,
              maxLines: 8,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          OutlinedButton(
            onPressed: vm.busy ? null : () => vm.save(),
            child: Text(
              widget.sandbox
                  ? 'Guardar respuesta de prueba'
                  : 'Guardar respuesta sin firma',
            ),
          ),
        ],
      ],
    ),
  );
}
