import 'package:flutter/foundation.dart';

abstract class TaskModel extends ChangeNotifier {
  bool busy = false;
  bool _closed = false;
  String? error;
  bool get active => !_closed;
  void update() {
    if (active) notifyListeners();
  }

  Future<void> perform(Future<void> Function() action) async {
    if (busy || !active) return;
    busy = true;
    error = null;
    update();
    try {
      await action();
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudo completar la operación. Revisa el archivo y los permisos del dispositivo.';
    } finally {
      busy = false;
      update();
    }
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
