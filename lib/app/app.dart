import 'package:material_ui/material_ui.dart';

import 'shell.dart';
import 'theme.dart';

class MyApp extends StatefulWidget {
  const MyApp({super.key});
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  ThemeMode mode = ThemeMode.system;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Certifica local',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    themeMode: mode,
    home: AppShell(
      onTheme: (dark) =>
          setState(() => mode = dark ? ThemeMode.dark : ThemeMode.light),
    ),
  );
}
