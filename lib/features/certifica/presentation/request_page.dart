import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../shared/components.dart';
import 'catalog.dart';
import 'request_model.dart';
import 'widgets/identity_step.dart';
import 'widgets/security_step.dart';
import 'widgets/delivery.dart';

class RequestPage extends StatefulWidget {
  final Procedure item;
  const RequestPage(this.item, {super.key});
  @override
  State<RequestPage> createState() => _RequestPageState();
}

class _RequestPageState extends State<RequestPage> {
  late final RequestModel vm = RequestModel(widget.item.id);
  @override
  void dispose() {
    vm.dispose();
    super.dispose();
  }

  Future<void> leave() async {
    if (vm.busy) return;
    if (vm.stage == Stage.secrets) {
      vm.back();
      return;
    }
    if (vm.dirty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            vm.result == null
                ? '¿Descartar los datos?'
                : '¿Ya guardaste tus archivos?',
          ),
          content: Text(
            vm.result == null ? 'Al salir perderás lo que escribiste.' : 'La aplicación no conserva una copia de la llave ni de la solicitud.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Salir'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (context, _) {
      final item = widget.item;
      final title = switch (vm.stage) {
        Stage.identity => vm.first ? 'Datos del titular' : 'Identificación',
        Stage.secrets => vm.seals ? 'Sellos por sucursal' : 'Protege tu llave',
        Stage.results => 'Archivos verificados localmente',
      };
      final card = Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (item.external)
              PortalStep(vm)
            else ...[
              Text(
                'Paso ${vm.stage.index + 1} de 3',
                style: context.type.labelLarge!.copyWith(
                  color: context.colors.primary,
                ),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: (vm.stage.index + 1) / 3,
                borderRadius: BorderRadius.circular(10),
              ),
              const SizedBox(height: 22),
              Text(title, style: context.type.titleLarge),
              switch (vm.stage) {
                Stage.identity => IdentityStep(vm),
                Stage.secrets => SecurityStep(vm),
                Stage.results => Delivery(vm),
              },
            ],
            if (vm.error != null) ...[
              const SizedBox(height: 16),
              Hint(vm.error!, error: true),
            ],
            if (vm.busy) ...[
              const SizedBox(height: 22),
              const LinearProgressIndicator(),
              const SizedBox(height: 10),
              const Text('Procesando en tu dispositivo…'),
            ] else if (!item.external && vm.result == null) ...[
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: vm.advance,
                iconAlignment: IconAlignment.end,
                icon: Icon(
                  vm.stage == Stage.identity ? Icons.arrow_forward : Icons.key,
                ),
                label: Text(
                  vm.stage == Stage.identity ? 'Continuar' : 'Generar archivos',
                ),
              ),
              if (vm.stage == Stage.secrets)
                TextButton(
                  onPressed: vm.back,
                  child: const Text('Volver a identificación'),
                ),
            ],
          ],
        ),
      );
      final summary = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(item.icon, item.color, size: 54),
          const SizedBox(height: 16),
          Text(item.title, style: context.type.headlineMedium),
          const SizedBox(height: 8),
          Text(
            item.description,
            style: context.type.bodyLarge!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            item.external
                ? 'Trámite en el portal oficial'
                : 'Archivos de salida  ·  ${item.output}',
            style: context.type.labelLarge!.copyWith(
              color: context.colors.primary,
            ),
          ),
        ],
      );
      return PopScope(
        canPop: !vm.busy && !vm.dirty && vm.stage == Stage.identity,
        onPopInvokedWithResult: (pop, _) {
          if (!pop) leave();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: leave),
            title: const Text('Trámites'),
            centerTitle: false,
          ),
          body: SafeArea(
            child: AbsorbPointer(
              absorbing: vm.busy,
              child: PageBody(
                [
                  LayoutBuilder(
                    builder: (context, box) => box.maxWidth >= 800
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 4, child: summary),
                              const SizedBox(width: 42),
                              Expanded(flex: 7, child: card),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              summary,
                              const SizedBox(height: 22),
                              card,
                            ],
                          ),
                  ),
                ],
                maxWidth: 1040,
                key: ValueKey(vm.stage),
              ),
            ),
          ),
        ),
      );
    },
  );
}
