import 'package:file_picker/file_picker.dart';

import '../../../core/crypto/der.dart';

Future<Bytes?> choose(String ext) async {
  final file = await FilePicker.pickFile(
    dialogTitle: 'Selecciona el archivo .$ext',
  );
  if (file == null) return null;
  if (!file.name.toLowerCase().endsWith('.$ext') ||
      (await file.length() ?? 0) > 65536) {
    throw FormatException('Elige un archivo .$ext de hasta 64 KB.');
  }
  final data = await file.readAsBytes();
  if (data.isEmpty || data.length > 65536) {
    throw const FormatException('El archivo está vacío o excede 64 KB.');
  }
  return data;
}

Future<void> save(String name, Bytes data) async {
  await FilePicker.saveFile(fileName: name, bytes: data);
}
