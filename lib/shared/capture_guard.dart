import 'package:material_ui/material_ui.dart';

/// A view owns its controllers. Only field identities, never contents, are
/// needed to decide whether leaving the view could discard a capture.
class CaptureGuard {
  final _fields = <Object>{};
  bool _asking = false;
  bool get dirty => _fields.isNotEmpty;
  void update(Object field, bool changed) {
    if (changed) {
      _fields.add(field);
    } else {
      _fields.remove(field);
    }
  }

  void clear() => _fields.clear();
  Future<bool> confirm(BuildContext context) async {
    if (!dirty) return true;
    if (_asking) return false;
    _asking = true;
    try {
      return await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
              title: const Text('¿Descartar la captura?'),
              content: const Text(
                'El contenido de esta herramienta se borrará al salir. Vuelve a la captura si necesitas copiarlo o guardar el archivo.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: const Text('Seguir editando'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: const Text('Descartar captura'),
                ),
              ],
            ),
          ) ==
          true;
    } finally {
      _asking = false;
    }
  }
}

class CaptureScope extends InheritedWidget {
  const CaptureScope({required this.guard, required super.child, super.key});
  final CaptureGuard guard;
  static void edit(BuildContext context, TextEditingController controller) {
    context.getInheritedWidgetOfExactType<CaptureScope>()?.guard.update(
      controller,
      controller.text.isNotEmpty,
    );
  }

  @override
  bool updateShouldNotify(CaptureScope oldWidget) => oldWidget.guard != guard;
}
