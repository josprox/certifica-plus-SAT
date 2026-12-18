import 'package:material_ui/material_ui.dart';

import '../../../../app/theme.dart';
import '../request_model.dart';

class Entry extends StatefulWidget {
  final RequestModel vm;
  final String id, label;
  final bool secret;
  Entry(this.vm, this.id, this.label, {this.secret = false})
    : super(key: ValueKey(id));
  @override
  State<Entry> createState() => _EntryState();
}

class _EntryState extends State<Entry> {
  bool visible = false;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextFormField(
      key: ValueKey(widget.id == 'mail' ? widget.vm.owner : null),
      initialValue: widget.vm.value(widget.id),
      onChanged: (value) => widget.vm.setValue(widget.id, value),
      obscureText: widget.secret && !visible,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: const ['rfc', 'rep', 'curp'].contains(widget.id)
          ? TextCapitalization.characters
          : TextCapitalization.none,
      keyboardType: widget.id == 'mail'
          ? TextInputType.emailAddress
          : TextInputType.text,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: widget.label,
        suffixIcon: widget.secret
            ? IconButton(
                onPressed: () => setState(() => visible = !visible),
                tooltip: visible ? 'Ocultar contraseña' : 'Mostrar contraseña',
                icon: Icon(
                  visible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              )
            : null,
      ),
    ),
  );
}

class FileField extends StatelessWidget {
  final RequestModel vm;
  final String title;
  final Attachment slot;
  const FileField(this.vm, this.title, this.slot, {super.key});
  @override
  Widget build(BuildContext context) {
    final cert = slot == Attachment.owner ? vm.owner : vm.rep;
    final isKey = slot == Attachment.key;
    final ready = isKey ? vm.hasKey : cert != null;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: c.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: ready ? c.primary : c.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => vm.pick(slot),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  ready
                      ? Icons.check_circle_outline
                      : isKey
                      ? Icons.key_rounded
                      : Icons.description_outlined,
                  color: c.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.type.titleSmall),
                      const SizedBox(height: 4),
                      Text(
                        !ready
                            ? 'Seleccionar archivo'
                            : isKey
                            ? 'Llave seleccionada · Cambiar'
                            : '${cert!.rfc} · ${cert.valid ? 'Vigente' : 'Fuera de vigencia'}\n${cert.name} · Vence ${cert.end.toLocal().toString().split(' ').first}',
                        style: context.type.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.folder_open_rounded, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
