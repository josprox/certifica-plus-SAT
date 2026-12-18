import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class WindowsBrowserButton extends StatefulWidget {
  const WindowsBrowserButton({super.key});
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  @override
  State<WindowsBrowserButton> createState() => _WindowsBrowserButtonState();
}

class _WindowsBrowserButtonState extends State<WindowsBrowserButton> {
  static const channel = MethodChannel('certifica/windows_browser');
  bool opening = false;

  Future<void> open() async {
    if (opening) return;
    setState(() => opening = true);
    String? message;
    try {
      await channel.invokeMethod<void>('openBlank');
    } on PlatformException {
      message = 'Windows no pudo abrir Internet Explorer. Puede estar deshabilitado o no estar instalado.';
    } on MissingPluginException {
      message = 'Esta versión de Windows no tiene disponible el acceso a Internet Explorer.';
    } finally {
      if (mounted) {
        setState(() => opening = false);
        if (message != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!WindowsBrowserButton.supported) return const SizedBox.shrink();
    const hint = 'Abrir Internet Explorer en about:blank';
    final icon = opening
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.language_rounded);
    if (MediaQuery.sizeOf(context).width < 1000) {
      return IconButton(
        tooltip: hint,
        onPressed: opening ? null : open,
        icon: icon,
      );
    }
    return Tooltip(
      message: hint,
      child: TextButton.icon(
        onPressed: opening ? null : open,
        icon: icon,
        label: const Text('Internet Explorer'),
      ),
    );
  }
}
