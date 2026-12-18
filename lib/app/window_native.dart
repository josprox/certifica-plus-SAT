// Estrella Music uses the single-window bridge. Keep that dependency here.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/legacy.dart';
import 'package:window_manager/window_manager.dart' show MaximizeButtonArea;

bool _ready = false;
bool get useCaption =>
    defaultTargetPlatform == TargetPlatform.windows && (_ready || kDebugMode);

Future<void> initializeWindow() async {
  if (!Platform.isWindows) return;
  await windowManager.ensureInitialized();
  if (await windowManager.getId() == 0) return;
  await windowManager.setMinimumSize(const Size(600, 420));
  await windowManager.setTitleBarStyle(
    TitleBarStyle.hidden,
    windowButtonVisibility: false,
  );
  _ready = true;
}

Widget caption({
  required Widget brand,
  required Widget arrows,
  required Widget actions,
  required Future<bool> Function() mayClose,
}) => _Caption(brand, arrows, actions, mayClose);

class _Caption extends StatefulWidget {
  const _Caption(this.brand, this.arrows, this.actions, this.mayClose);
  final Widget brand, arrows, actions;
  final Future<bool> Function() mayClose;
  @override
  State<_Caption> createState() => _CaptionState();
}

class _CaptionState extends State<_Caption> with WindowListener {
  bool maximized = false;
  bool closing = false;

  @override
  void initState() {
    super.initState();
    if (!_ready) return;
    windowManager.addListener(this);
    windowManager.setPreventClose(true);
    sync();
  }

  @override
  void dispose() {
    if (_ready) {
      windowManager.removeListener(this);
      windowManager.setPreventClose(false);
    }
    super.dispose();
  }

  Future<void> sync() async {
    final value = await windowManager.isMaximized();
    if (mounted && value != maximized) setState(() => maximized = value);
  }

  @override
  void onWindowMaximize() => sync();
  @override
  void onWindowUnmaximize() => sync();
  @override
  void onWindowRestore() => sync();

  @override
  Future<void> onWindowClose() async {
    if (closing) return;
    closing = true;
    try {
      if (await widget.mayClose() && mounted && _ready) {
        await windowManager.destroy();
      }
    } finally {
      closing = false;
    }
  }

  Future<void> toggle() async {
    if (!_ready) return;
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
    await sync();
  }

  Widget drag(Widget child) => _ready ? DragToMoveArea(child: child) : child;

  @override
  Widget build(BuildContext context) {
    final maximize = _Control(
      maximized ? 'Restaurar' : 'Maximizar',
      maximized ? Icons.filter_none_rounded : Icons.crop_square_rounded,
      maximized ? 13 : 15,
      toggle,
    );
    return SizedBox(
      height: 44,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          drag(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(child: widget.brand),
            ),
          ),
          widget.arrows,
          Expanded(child: drag(const ColoredBox(color: Colors.transparent))),
          widget.actions,
          const VerticalDivider(indent: 13, endIndent: 13),
          _Control('Minimizar', Icons.remove_rounded, 17, () {
            if (_ready) windowManager.minimize();
          }),
          if (_ready) MaximizeButtonArea(child: maximize) else maximize,
          _Control(
            'Cerrar',
            Icons.close_rounded,
            17,
            onWindowClose,
            close: true,
          ),
        ],
      ),
    );
  }
}

class _Control extends StatefulWidget {
  const _Control(
    this.label,
    this.icon,
    this.size,
    this.action, {
    this.close = false,
  });
  final String label;
  final IconData icon;
  final double size;
  final VoidCallback action;
  final bool close;
  @override
  State<_Control> createState() => _ControlState();
}

class _ControlState extends State<_Control> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return Tooltip(
      message: widget.label,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: widget.action,
          onHover: (value) => setState(() => hover = value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            width: 46,
            color: !hover
                ? Colors.transparent
                : widget.close
                ? const Color(0xffe81123)
                : color.withValues(alpha: .08),
            child: Icon(
              widget.icon,
              size: widget.size,
              color: hover && widget.close ? Colors.white : color,
            ),
          ),
        ),
      ),
    );
  }
}
