import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/crypto/certifica.dart';
import '../core/crypto/der.dart';
import '../core/crypto/verify.dart';
import '../shared/files.dart';
import 'solicitud.dart';

class Workflow extends StatefulWidget {
  final FlowType type;
  final String title;
  const Workflow(this.type, this.title, {super.key});
  @override
  State<Workflow> createState() => _WorkflowState();
}

class _WorkflowState extends State<Workflow> {
  final fields = <String, TextEditingController>{};
  final branches = [0];
  int next = 1;
  bool busy = false;
  Certificate? owner, rep;
  Bytes? keyData;
  Outputs? result;
  String? error, inspection;
  FlowType get type => widget.type;
  bool get seals => type == FlowType.sellos;
  bool get legal => type == FlowType.moral;
  bool get satId => type == FlowType.satId;
  bool get first => type == FlowType.alta || satId;
  bool authorized = false;
  TextEditingController field(String id) =>
      fields.putIfAbsent(id, TextEditingController.new);
  String value(String id) => field(id).text.trim();
  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Widget input(String id, String label, {bool secret = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      key: ValueKey(id),
      controller: field(id),
      obscureText: secret,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: label),
      keyboardType: id == 'mail'
          ? TextInputType.emailAddress
          : TextInputType.text,
    ),
  );
  Widget section(String text) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 14),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );
  Future<void> protect(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudo completar la operación. Revisa los archivos y los permisos del dispositivo.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget pick(String label, String id) {
    final cert = id == 'owner' ? owner : rep;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: OutlinedButton.icon(
        icon: const Icon(Icons.folder_open),
        onPressed: () => protect(() async {
          final data = await choose(id == 'key' ? 'key' : 'cer');
          if (data == null || !mounted) return;
          if (id == 'key') {
            keyData = data;
            return;
          }
          final loaded = Certificate(data);
          if (id == 'owner') {
            owner = loaded;
            field('mail').text = loaded.subject[email] ?? '';
          } else {
            rep = loaded;
          }
        }),
        label: Text(
          id == 'key'
              ? keyData == null
                    ? label
                    : 'Llave seleccionada · Cambiar'
              : cert == null
              ? label
              : '${cert.rfc} · ${cert.valid ? 'Vigente' : 'Fuera de vigencia'} · Cambiar',
        ),
      ),
    );
  }

  List<Widget> passwords(String id) => [
    input('pwd$id', 'Nueva contraseña', secret: true),
    input('confirm$id', 'Confirmar contraseña', secret: true),
  ];
  Future<void> generate() async {
    if (satId && !authorized) {
      throw const FormatException(
        'Primero solicita y recibe la autorización de SAT ID.',
      );
    }
    final job = Job(
      type,
      rfc: value('rfc').toUpperCase(),
      curp: value('curp').toUpperCase(),
      representative: value('rep').toUpperCase(),
      mail: value('mail'),
      certificate: owner?.raw,
      signer: rep?.raw,
      privateKey: keyData,
      current: field('old').text,
      password: field('pwd').text,
      confirmation: field('confirm').text,
      hint: value('hint'),
      secondHint: value('hint2'),
      branches: [
        for (final i in branches)
          (
            name: value('name$i'),
            password: field('pwd$i').text,
            confirmation: field('confirm$i').text,
          ),
      ],
    );
    result = await compute(process, job);
    if (!mounted) return;
    for (final f in fields.values) {
      f.clear();
    }
    keyData = null;
  }

  Widget portal() => FilledButton.icon(
    onPressed: () => protect(() async {
      if (!await launchUrl(
        Uri.parse('https://aplicacionesc.mat.sat.gob.mx/certisat/'),
        mode: LaunchMode.externalApplication,
      )) {
        throw const FormatException('No se pudo abrir CertiSAT.');
      }
    }),
    icon: const Icon(Icons.open_in_new),
    label: const Text('Abrir CertiSAT Web'),
  );
  List<Widget> form() => [
    if (satId) ...[
      const Text(
        'Para personas físicas mayores de edad cuya e.firma venció hace un año o menos al solicitar autorización. Después de la respuesta positiva, genera el .req y conserva tu nueva llave.',
      ),
      OutlinedButton.icon(
        onPressed: () => protect(() async {
          if (!await launchUrl(
            Uri.parse('https://satid.sat.gob.mx/'),
            mode: LaunchMode.externalApplication,
          )) {
            throw const FormatException('No se pudo abrir SAT ID.');
          }
        }),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Solicitar autorización en SAT ID'),
      ),
      CheckboxListTile(
        value: authorized,
        onChanged: (v) => setState(() => authorized = v ?? false),
        title: const Text('Ya recibí la autorización de SAT ID'),
      ),
    ],
    if (first) ...[
      section('Datos del contribuyente'),
      input('rfc', 'RFC del titular'),
      input('curp', 'CURP del titular (persona física)'),
      input('rep', 'RFC del representante, si aplica'),
    ] else ...[
      if (legal)
        const Text(
          'Para empresas cuya e.firma venció hace un año o menos. Se requiere la e.firma vigente del mismo representante legal.',
        ),
      section('Identifica al titular'),
      pick('Certificado del titular .cer', 'owner'),
      if (owner != null)
        Text(
          '${owner!.name} · Vence el ${owner!.end.toLocal().toString().split(' ').first}',
        ),
      if (legal) pick('Certificado del representante .cer', 'rep'),
      pick(legal ? 'Llave del representante .key' : 'Llave actual .key', 'key'),
      input('old', 'Contraseña de la llave actual', secret: true),
    ],
    if (!seals) ...[
      input('mail', 'Correo electrónico'),
      section('Protege la nueva llave'),
      const Text(
        'Usa de 8 a 256 caracteres. Guarda la contraseña en un lugar seguro.',
      ),
      const SizedBox(height: 12),
      ...passwords(''),
      input('hint', 'Pista opcional (se guarda en texto plano)'),
      input('hint2', 'Segunda pista opcional'),
    ] else ...[
      for (final (index, i) in branches.indexed) ...[
        Row(
          children: [
            Expanded(child: section('Sucursal ${index + 1}')),
            if (branches.length > 1)
              IconButton(
                onPressed: () => setState(() {
                  branches.remove(i);
                  for (final id in ['pwd', 'confirm', 'name']) {
                    fields.remove('$id$i')?.dispose();
                  }
                }),
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Quitar sucursal',
              ),
          ],
        ),
        input('name$i', 'Nombre de la sucursal'),
        ...passwords('$i'),
      ],
      if (branches.length < 30)
        TextButton.icon(
          onPressed: () => setState(() => branches.add(next++)),
          icon: const Icon(Icons.add),
          label: const Text('Agregar sucursal'),
        ),
    ],
    const SizedBox(height: 10),
    FilledButton.icon(
      onPressed: () => protect(generate),
      icon: const Icon(Icons.key),
      label: const Text('Generar archivos'),
    ),
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SafeArea(
      child: SingleChildScrollView(
        key: ValueKey(result != null),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 610),
            child: AbsorbPointer(
              absorbing: busy,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (type == FlowType.enviar || type == FlowType.revocar) ...[
                    section('Continúa en el sitio del SAT'),
                    if (type == FlowType.enviar) ...[
                      OutlinedButton.icon(
                        onPressed: () => protect(() async {
                          inspection = null;
                          final data = await choose('ren');
                          if (data != null) {
                            inspection = await compute(inspectRenewal, data);
                          }
                        }),
                        icon: const Icon(Icons.fact_check_outlined),
                        label: const Text('Comprobar .ren en este dispositivo'),
                      ),
                      if (inspection != null) Text(inspection!),
                      const SizedBox(height: 16),
                    ],
                    Text(
                      type == FlowType.enviar
                          ? 'Inicia sesión en CertiSAT Web, elige Renovación del certificado y selecciona tu archivo .ren. Conserva el acuse y la llave nueva.'
                          : 'Selecciona Revocación de certificado en CertiSAT Web. Antes de confirmar, revisa el RFC y el número de serie del certificado.',
                    ),
                    const SizedBox(height: 20),
                    portal(),
                  ] else if (result != null) ...[
                    section('Archivos verificados localmente'),
                    const Text(
                      'Guarda todos los archivos antes de salir. Conserva tu .key cifrada en privado y separada de la contraseña.',
                    ),
                    const SizedBox(height: 16),
                    for (final file in result!.entries)
                      OutlinedButton.icon(
                        onPressed: () =>
                            protect(() => save(file.key, file.value)),
                        icon: const Icon(Icons.file_download_outlined),
                        label: Text(file.key),
                      ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => protect(
                        () =>
                            save('Certifica_${type.name}.zip', bundle(result!)),
                      ),
                      icon: const Icon(Icons.archive_outlined),
                      label: const Text('Guardar todo en ZIP'),
                    ),
                    if (satId) ...[
                      const Text(
                        'En CertiSAT elige Renovación del certificado con SAT ID y presenta el .req. Conserva el acuse.',
                      ),
                      portal(),
                    ],
                    if (!first) ...[
                      const SizedBox(height: 20),
                      Text(
                        'En CertiSAT selecciona únicamente el archivo ${seals ? '.sdg' : '.ren'} para la solicitud.',
                      ),
                      portal(),
                    ],
                  ] else
                    ...form(),
                  if (busy) ...[
                    const SizedBox(height: 18),
                    const LinearProgressIndicator(),
                    const Text('Procesando en este dispositivo…'),
                  ],
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
