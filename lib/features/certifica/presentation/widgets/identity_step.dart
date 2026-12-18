import 'package:material_ui/material_ui.dart';

import '../../../../shared/components.dart';
import '../../data/services.dart';
import '../request_model.dart';
import 'fields.dart';

class IdentityStep extends StatelessWidget {
  final RequestModel vm;
  const IdentityStep(this.vm, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (vm.satId) ...[
        const Hint(
          'Para personas físicas mayores de edad cuya e.firma venció hace un año o menos cuando solicitaron autorización.',
        ),
        TextButton.icon(
          onPressed: () => vm.open(Portal.satId),
          icon: const Icon(Icons.open_in_new),
          label: const Text('Abrir SAT ID'),
        ),
        CheckboxListTile(
          value: vm.authorized,
          onChanged: (v) => vm.authorize(v ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Ya recibí la autorización de SAT ID'),
        ),
      ],
      if (vm.first) ...[
        Entry(vm, 'rfc', 'RFC del titular'),
        Entry(vm, 'curp', 'CURP de persona física'),
        if (!vm.satId) Entry(vm, 'rep', 'RFC del representante, si aplica'),
      ] else ...[
        if (vm.legal)
          const Hint(
            'Usa el certificado vencido de la empresa y la e.firma vigente del mismo representante legal.',
          ),
        FileField(vm, 'Certificado del titular .cer', Attachment.owner),
        if (vm.legal)
          FileField(
            vm,
            'Certificado del representante .cer',
            Attachment.representative,
          ),
        FileField(
          vm,
          vm.legal ? 'Llave del representante .key' : 'Llave actual .key',
          Attachment.key,
        ),
        Entry(vm, 'old', 'Contraseña actual', secret: true),
      ],
      if (!vm.seals) Entry(vm, 'mail', 'Correo electrónico'),
    ],
  );
}
