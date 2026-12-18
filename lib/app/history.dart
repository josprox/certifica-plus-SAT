import '../features/certifica/presentation/catalog.dart';

/// Solo guarda destinos. Las llaves, contraseñas y resultados pertenecen al
/// formulario activo y se eliminan al confirmar la salida.
typedef Location = ({int section, Procedure? procedure});

class NavigationHistory {
  final _entries = <Location>[(section: 0, procedure: null)];
  int _cursor = 0;
  Location get current => _entries[_cursor];
  bool get canBack => _cursor > 0;
  bool get canForward => _cursor + 1 < _entries.length;

  void visit(Location target) {
    if (target == current) return;
    _entries.removeRange(_cursor + 1, _entries.length);
    _entries.add(target);
    if (_entries.length > 100) _entries.removeAt(0);
    _cursor = _entries.length - 1;
  }

  void back() {
    if (canBack) _cursor--;
  }

  void forward() {
    if (canForward) _cursor++;
  }
}
