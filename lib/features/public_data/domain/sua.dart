import 'dart:convert';

enum SuaFile {
  movements(
    'Movimientos IMSS',
    'SuaMovt',
    49,
    'Registro patronal | NSS | Movimiento | DDMMAAAA | Folio | Días | Salario o aportación',
    'A0000000000|01010101010|07|01022025|||320.50',
  ),
  loans(
    'Créditos INFONAVIT',
    'SuaMovCr',
    52,
    'Registro patronal | NSS | Crédito | Movimiento | DDMMAAAA | Tipo de descuento | Valor | Tabla S/N',
    'A0000000000|01010101010|0100000000|15|01022025|1|12.50|N',
  );

  const SuaFile(this.label, this.file, this.width, this.guide, this.sample);
  final String label, file, guide, sample;
  final int width;
}

String suaText((String, SuaFile) input) {
  final (source, format) = input;
  final output = <String>[], seen = <String>{};
  for (final (index, line) in const LineSplitter().convert(source).indexed) {
    if (line.trim().isEmpty) continue;
    Never reject(String message) =>
        throw FormatException('Fila ${index + 1} · $message');
    final f = line
        .split(RegExp(r'[|\t]'))
        .map((v) => v.trim().toUpperCase())
        .toList();
    final loans = format == SuaFile.loans;
    if (f.length != (loans ? 8 : 7)) reject('Revisa el número de campos.');
    if (!RegExp(r'^[A-Z0-9/]{11}$').hasMatch(f[0]) ||
        !RegExp(r'^\d{11}$').hasMatch(f[1])) {
      reject('Verifica el registro patronal y el NSS.');
    }
    final date = f[loans ? 4 : 3];
    if (!RegExp(r'^\d{8}$').hasMatch(date)) {
      reject('La fecha requiere ocho dígitos.');
    }
    final iso =
        '${date.substring(4)}-${date.substring(2, 4)}-${date.substring(0, 2)}';
    final parsed = DateTime.tryParse(iso);
    if (parsed == null ||
        !parsed.toIso8601String().startsWith(iso) ||
        loans && parsed.year <= 1972) {
      reject('Fecha inválida.');
    }
    String fixed(String value, int whole, int digits) {
      final parts = value.split('.');
      if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(value) ||
          parts.first.length > whole ||
          parts.length > 1 && parts.last.length > digits) {
        reject('Revisa el importe y sus decimales.');
      }
      final result =
          parts.first.padLeft(whole, '0') +
          (parts.length > 1 ? parts.last : '').padRight(digits, '0');
      if (int.parse(result) == 0) reject('El importe debe ser positivo.');
      return result;
    }

    final String row;
    if (loans) {
      if (!RegExp(r'^\d{10}$').hasMatch(f[2])) {
        reject('Crédito de diez dígitos requerido.');
      }
      final prefix = int.parse(f[2].substring(0, 2));
      if (prefix == 0 || prefix > 32 && prefix <= 72 || !seen.add(f[2])) {
        reject('Crédito repetido o prefijo incorrecto.');
      }
      if (!{'15', '16', '17', '18', '19', '20'}.contains(f[3]) ||
          !{'S', 'N'}.contains(f[7])) {
        reject('Revisa el movimiento o la tabla de disminución.');
      }
      final value = switch (f[5]) {
        '1' => '00${fixed(f[6], 2, 2)}00',
        '2' => '${fixed(f[6], 5, 2)}0',
        '3' => '0${fixed(f[6], 3, 4)}',
        _ => reject('El descuento debe ser 1, 2 o 3.'),
      };
      row = f.take(6).join() + value + f[7];
    } else {
      final type = f[2];
      if (!{'02', '07', '08', '09', '11', '12'}.contains(type)) {
        reject('Movimiento desconocido.');
      }
      final money = {'07', '08', '09'}.contains(type);
      final days = type == '11' || type == '12';
      if (type == '12'
          ? !RegExp(r'^[A-Z]{2}\d{6}$').hasMatch(f[4])
          : f[4].isNotEmpty) {
        reject('Revisa el folio de incapacidad.');
      }
      if (days
          ? !RegExp(r'^(0?[1-9]|[1-9]\d)$').hasMatch(f[5])
          : f[5].isNotEmpty) {
        reject('Revisa los días.');
      }
      if (!money && f[6].isNotEmpty) {
        reject('El movimiento no incluye importe.');
      }
      row =
          f.take(4).join() +
          f[4].padRight(8) +
          f[5].padLeft(2, '0') +
          (money ? fixed(f[6], 5, 2) : '0000000');
      if (!seen.add(row)) reject('Movimiento repetido.');
    }
    if (row.length != format.width) reject('Longitud inválida.');
    output.add(row);
  }
  if (output.isEmpty) throw const FormatException('Agrega al menos una fila.');
  return output.join('\r\n');
}
