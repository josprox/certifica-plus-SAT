import 'package:material_ui/material_ui.dart';

import '../../../../app/theme.dart';
import '../request_model.dart';
import 'fields.dart';

class SecurityStep extends StatelessWidget {
  final RequestModel vm;
  const SecurityStep(this.vm, {super.key});
  List<Widget> passwords(String suffix) => [
    Entry(vm, 'pwd$suffix', 'Nueva contraseña', secret: true),
    Entry(vm, 'confirm$suffix', 'Confirmar contraseña', secret: true),
  ];
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 10),
      const Text(
        'Usa de 8 a 256 caracteres. Conserva la contraseña en un lugar seguro.',
      ),
      if (!vm.seals) ...[
        ...passwords(''),
        const SizedBox(height: 12),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          maintainState: true,
          title: const Text('Pistas opcionales'),
          subtitle: const Text('Se guardan en texto plano.'),
          childrenPadding: const EdgeInsets.only(bottom: 12),
          children: [
            Entry(vm, 'hint', 'Primera pista'),
            Entry(vm, 'hint2', 'Segunda pista'),
          ],
        ),
      ] else ...[
        for (final (index, i) in vm.branches.indexed)
          Column(
            key: ValueKey(i),
            children: [
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Sucursal ${index + 1}',
                      style: context.type.titleMedium,
                    ),
                  ),
                  if (vm.branches.length > 1)
                    IconButton(
                      tooltip: 'Quitar sucursal',
                      onPressed: () => vm.removeBranch(i),
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              ),
              Entry(vm, 'name$i', 'Nombre de la sucursal'),
              ...passwords('$i'),
              const SizedBox(height: 14),
              const Divider(),
            ],
          ),
        if (vm.branches.length < 30)
          TextButton.icon(
            onPressed: vm.addBranch,
            icon: const Icon(Icons.add),
            label: const Text('Agregar sucursal'),
          ),
      ],
    ],
  );
}
