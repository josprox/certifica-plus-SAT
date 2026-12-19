import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../features/certifica/presentation/catalog.dart';
import '../features/certifica/presentation/request_model.dart';
import '../features/certifica/presentation/request_page.dart';
import '../features/cfdi/domain/environment.dart';
import '../features/cfdi/presentation/cfdi_page.dart';
import '../features/public_data/presentation/data_page.dart';
import '../features/home/home_page.dart';
import '../features/verify/verification_page.dart';
import '../features/help/help_page.dart';
import '../shared/capture_guard.dart';
import 'history.dart';
import 'history_bar.dart';
import 'navigation.dart';
import 'theme.dart';
import 'window.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.onTheme});
  final ValueChanged<bool> onTheme;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin {
  final history = NavigationHistory();
  final capture = CaptureGuard();
  bool collapsed = false, confirming = false;
  RequestModel? request;
  CfdiEnvironment environment = CfdiEnvironment.production;

  Future<void> switchEnvironment(bool sandbox) async {
    if (busy) return;
    if (capture.dirty && !await capture.confirm(context)) return;
    if (!mounted) return;
    if (!sandbox) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Usar el SAT en producción?'),
          content: const Text(
            'Se borrarán los datos temporales de CFDI y Datos. Las siguientes consultas de CFDI irán al SAT cuando pulses Consultar. Los trámites de e.firma no cambian.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Usar producción'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    capture.clear();
    setState(
      () => environment = sandbox
          ? CfdiEnvironment.sandbox
          : CfdiEnvironment.production,
    );
  }

  late final animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: 1,
  );
  double direction = 1;
  final visited = <int>{0};

  late final destinations = <Destination>[
    Destination(
      'Inicio',
      Icons.home_outlined,
      Icons.home_rounded,
      () => HomePage(onCatalog: () => select(1), onOpen: open),
    ),
    Destination(
      'Trámites',
      Icons.grid_view_outlined,
      Icons.grid_view_rounded,
      () => CatalogPage(onOpen: open),
    ),
    Destination(
      'Verificar',
      Icons.fact_check_outlined,
      Icons.fact_check_rounded,
      () => const VerificationPage(),
    ),
    Destination(
      'CFDI',
      Icons.receipt_long_outlined,
      Icons.receipt_long,
      () => CfdiPage(key: ValueKey(environment), environment: environment),
    ),
    Destination(
      'Datos',
      Icons.folder_outlined,
      Icons.folder,
      () => DataPage(
        capture: capture,
        key: ValueKey(environment),
        sandbox: environment == CfdiEnvironment.sandbox,
      ),
    ),
    Destination(
      'Ayuda',
      Icons.help_outline,
      Icons.help_rounded,
      () => const HelpPage(),
    ),
  ];
  bool get busy => confirming || request?.busy == true;
  bool get canBack =>
      !busy && (request?.stage == Stage.secrets || history.canBack);
  bool get canForward =>
      !busy && (request?.canResume == true || history.canForward);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(shortcut);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(shortcut);
    request?.dispose();
    animation.dispose();
    super.dispose();
  }

  bool shortcut(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        !keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      back();
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      forward();
      return true;
    }
    return false;
  }

  void refresh() => setState(() {});
  void select(int section) => visit((section: section, procedure: null));
  void open(Procedure item) => visit((section: 1, procedure: item));
  void visit(Location target) {
    if (target != history.current) change(() => history.visit(target));
  }

  void back() {
    if (!canBack) return;
    if (request?.stage == Stage.secrets) {
      request!.back();
      return;
    }
    change(history.back, reverse: true);
  }

  void forward() {
    if (!canForward) return;
    if (request?.canResume == true) {
      request!.advance();
      return;
    }
    change(history.forward);
  }

  Future<bool> mayClose() async {
    if (busy || ModalRoute.of(context)?.isCurrent != true) return false;
    final current = request;
    if (current == null || !current.dirty) return capture.confirm(context);
    confirming = true;
    try {
      return await confirmExit(context, current) && mounted;
    } finally {
      confirming = false;
    }
  }

  Future<void> change(VoidCallback move, {bool reverse = false}) async {
    if (busy) return;
    final current = request;
    if ((capture.dirty || current?.dirty == true) && !await mayClose()) return;
    capture.clear();
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    current?.dispose();
    move();
    final location = history.current;
    final item = location.procedure;
    request = item == null
        ? null
        : (RequestModel(item.id)..addListener(refresh));
    // Mantén búsqueda y desplazamiento, pero no los datos del verificador.
    if (location.section != 2) visited.remove(2);
    if (location.section != 3) visited.remove(3);
    if (location.section != 4) visited.remove(4);
    if (item == null) visited.add(location.section);
    direction = reverse ? -1 : 1;
    refresh();
    if (!MediaQuery.disableAnimationsOf(context)) animation.forward(from: 0);
  }

  Widget content() {
    final location = history.current;
    final active = request == null ? location.section : destinations.length;
    final stack = IndexedStack(
      index: active,
      sizing: StackFit.expand,
      children: [
        for (final (index, destination) in destinations.indexed)
          ExcludeFocus(
            excluding: index != active,
            child: visited.contains(index)
                ? destination.page()
                : const SizedBox.shrink(),
          ),
        if (request != null)
          RequestPage(location.procedure!, request!, key: ObjectKey(request)),
      ],
    );
    return AnimatedBuilder(
      animation: animation,
      child: stack,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(animation.value);
        return Transform.translate(
          offset: Offset(direction * 18 * (1 - t), 0),
          child: Opacity(opacity: .7 + .3 * t, child: child),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final rail = width >= Layout.rail;
    final expandable = width >= Layout.expanded;
    final c = context.colors;
    final nav = AppNavigation(
      items: destinations,
      index: history.current.section,
      select: select,
      rail: rail,
      expandable: expandable,
      expanded: expandable && !collapsed,
      toggle: () => setState(() => collapsed = !collapsed),
    );
    final bar = HistoryBar(
      sandbox: environment == CfdiEnvironment.sandbox,
      onSandbox: switchEnvironment,
      mayClose: mayClose,
      back: canBack ? back : null,
      forward: canForward ? forward : null,
      onTheme: widget.onTheme,
    );
    return PopScope(
      canPop: !history.canBack && request == null,
      onPopInvokedWithResult: (pop, _) {
        if (!pop) back();
      },
      child: Scaffold(
        backgroundColor: c.surface,
        bottomNavigationBar: rail ? null : SafeArea(top: false, child: nav),
        body: SafeArea(
          bottom: rail,
          child: Column(
            children: [
              if (useCaption) bar,
              Expanded(
                child: Row(
                  children: [
                    if (rail) nav,
                    Expanded(
                      child: Padding(
                        padding: rail
                            ? const EdgeInsets.fromLTRB(0, 12, 12, 12)
                            : EdgeInsets.zero,
                        child: Material(
                          color: c.surfaceContainerLowest,
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(rail ? 22 : 0),
                            side: rail
                                ? BorderSide(color: c.outlineVariant)
                                : BorderSide.none,
                          ),
                          child: Column(
                            children: [
                              if (!useCaption) bar,
                              Expanded(child: content()),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
