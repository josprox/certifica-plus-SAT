import 'package:material_ui/material_ui.dart';

import '../../../../app/theme.dart';
import '../../../../shared/components.dart';
import '../../data/services.dart';
import '../../domain/request.dart';
import '../request_model.dart';

class PortalButton extends StatelessWidget {
  final RequestModel vm;
  const PortalButton(this.vm, {super.key});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => vm.open(Portal.certisat),
    icon: const Icon(Icons.open_in_new, size: 18),
    label: const Text('Abrir CertiSAT Web'),
  );
}

class PortalStep extends StatelessWidget {
  final RequestModel vm;
  const PortalStep(this.vm, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (vm.type == FlowType.enviar) ...[
        const Text(
          'Puedes comprobar el archivo aquí antes de presentarlo. El envío se hace en el portal oficial.',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: vm.inspect,
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('Comprobar .ren'),
        ),
        if (vm.inspection != null) Hint(vm.inspection!),
        const SizedBox(height: 18),
        const Text(
          'En CertiSAT elige Renovación del certificado, selecciona el .ren y conserva el acuse.',
        ),
      ] else
        const Hint(
          'En CertiSAT elige Revocación de certificado. Revisa el RFC y el número de serie antes de confirmar. La revocación es definitiva.',
          icon: Icons.warning_amber_rounded,
        ),
      const SizedBox(height: 22),
      PortalButton(vm),
    ],
  );
}

class Delivery extends StatelessWidget {
  final RequestModel vm;
  const Delivery(this.vm, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 12),
      const Text(
        'Guarda tus archivos antes de salir. Mantén la llave y las pistas en privado.',
      ),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: () => vm.save(),
        icon: const Icon(Icons.download_rounded),
        label: const Text('Guardar todo en ZIP'),
      ),
      const SizedBox(height: 14),
      for (final name in vm.result!.keys)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            name.endsWith('.key') ? Icons.key : Icons.description_outlined,
            color: context.colors.primary,
          ),
          title: Text(name, style: context.type.bodySmall),
          trailing: const Icon(Icons.download_outlined),
          onTap: () => vm.save(name),
        ),
      if (vm.type != FlowType.alta) ...[
        const SizedBox(height: 16),
        Hint(
          vm.satId
              ? 'Selecciona Renovación del certificado con SAT ID en CertiSAT y presenta el .req.'
              : 'Presenta el archivo ${vm.seals ? '.sdg' : '.ren'} en CertiSAT. Conserva el ZIP como respaldo privado.',
        ),
        const SizedBox(height: 12),
        PortalButton(vm),
      ],
    ],
  );
}
