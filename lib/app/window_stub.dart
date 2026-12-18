import 'package:flutter/widgets.dart';

Future<void> initializeWindow() async {}
bool get useCaption => false;
Widget caption({
  required Widget brand,
  required Widget arrows,
  required Widget actions,
  required Future<bool> Function() mayClose,
}) => const SizedBox.shrink();
