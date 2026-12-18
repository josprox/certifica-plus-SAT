import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../shared/components.dart';
import 'verification_model.dart';

class VerificationPage extends StatefulWidget {
  const VerificationPage({super.key});
  @override
  State<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends State<VerificationPage> {
  final vm = VerificationModel();
  @override
  void dispose() {
    vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (context, _) => PageBody([
      Text('Verificar archivos', style: context.type.headlineMedium),
      const SizedBox(height: 10),
      Text(
        'Selecciona qué quieres comprobar. El archivo se analiza en este dispositivo y no se envía al SAT.',
        style: context.type.bodyLarge!.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 24),
      Panel(
        padding: 8,
        child: Column(
          children: [
            for (final f in Format.values)
              ListTile(
                enabled: !vm.busy,
                onTap: () => vm.select(f),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                contentPadding: const EdgeInsets.all(12),
                leading: Container(
                  width: 54,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: context.colors.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '.${f.name}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: context.colors.onPrimaryContainer,
                    ),
                  ),
                ),
                title: Text(f.label),
                subtitle: Text(f.detail),
                trailing: const Icon(Icons.folder_open_rounded),
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (vm.busy) const LinearProgressIndicator(),
      if (vm.report != null || vm.error != null) ...[
        Hint(
          vm.report ?? vm.error!,
          error: vm.error != null,
          icon: Icons.check_circle_outline,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: vm.clear,
            child: const Text('Borrar resultado'),
          ),
        ),
      ],
      const SizedBox(height: 12),
      const Hint(
        'Esta revisión local no confirma la aceptación del trámite, la confianza en el emisor ni el estado de revocación. Nunca necesitas seleccionar una llave privada para esta consulta.',
        icon: Icons.privacy_tip_outlined,
      ),
    ], maxWidth: 790),
  );
}
