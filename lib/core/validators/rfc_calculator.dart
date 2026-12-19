// Adapted from calcula-rfc, copyright 2024 Gerardo Lucero, MIT.
// See assets/sat/LICENSE-calcula-rfc.txt.
import 'rules.dart';

const _check = '0123456789ABCDEFGHIJKLMN&OPQRSTUVWXYZ Ñ';
const _digits = '123456789ABCDEFGHIJKLMNPQRSTUVWXYZ';
const _excluded = {
  'DE',
  'LA',
  'LAS',
  'MC',
  'VON',
  'DEL',
  'LOS',
  'Y',
  'MAC',
  'VAN',
  'MI',
};
const _omit = {'MARIA', 'MA', 'JOSE', 'J'};
final _reserved = 'BUEI BUEY CACA CACO CAGA CAGO CAKA CAKO COGE COJA COJE COJI COJO CULO FETO GUEY JOTO KACA KACO KAGA KAGO KOGE KOJO KAKA KULO MAME MAMO MEAR MEAS MEON MION MOCO MULA PEDA PEDO PENE PUTA PUTO QULO RATA RUIN'
    .split(' ')
    .toSet();

String rfcDigit(String base) {
  require(
    base.length == 11 || base.length == 12,
    'Se requieren 11 o 12 caracteres.',
  );
  final s = base.toUpperCase().padLeft(12);
  var n = 0;
  for (var i = 0; i < 12; i++) {
    final k = _check.indexOf(s[i]);
    require(k >= 0, 'Carácter inválido.');
    n += k * (13 - i);
  }
  return '0123456789A'[(11 - n % 11) % 11];
}

bool rfcChecksum(String code) =>
    validRfc(code) &&
    ({'XEXX010101000', 'XAXX010101000'}.contains(code) ||
        rfcDigit(code.substring(0, code.length - 1)) == code[code.length - 1]);

String _clean(String s) {
  var value = s
      .toUpperCase()
      .replaceAll('N\u0303', 'Ñ')
      .replaceAll(RegExp(r"[\u0300-\u036f.'\-,]"), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
  for (final group in ['AÁÀÄÂÃÅ', 'EÉÈËÊ', 'IÍÌÏÎ', 'OÓÒÖÔÕ', 'UÚÙÜÛ', 'CÇ']) {
    value = value.replaceAll(RegExp('[$group]'), group[0]);
  }
  require(
    RegExp(r'^[A-ZÑ& 0-9]*$').hasMatch(value),
    'Hay caracteres no admitidos en el nombre.',
  );
  return value;
}

String _letters(String s) => s
    .split(' ')
    .where((x) => !_excluded.contains(x))
    .join(' ')
    .replaceAll('Ñ', 'N');
String _take(String s, int n) =>
    s.replaceAll(' ', '').padRight(n, 'X').substring(0, n);

String _homonym(String full) {
  const values = '0123456789&ABCDEFGHI_JKLMNOPQR__STUVWXYZÑ';
  final digits = StringBuffer('0');
  for (final ch in full.split('')) {
    final i = ch == ' ' ? 0 : values.indexOf(ch);
    digits.write(i.toString().padLeft(2, '0'));
  }
  final s = digits.toString();
  var sum = 0;
  for (int i = 1; i < s.length; i++) {
    final next = s.codeUnitAt(i) - 48;
    sum += ((s.codeUnitAt(i - 1) - 48) * 10 + next) * next;
  }
  return _digits[(sum % 1000) ~/ 34] + _digits[(sum % 1000) % 34];
}

String estimateRfc(
  String names,
  String paternal,
  String maternal,
  String birth,
) {
  final n = _clean(names), p = _clean(paternal), m = _clean(maternal);
  final a = _letters(p), b = _letters(m);
  require(
    n.isNotEmpty && (a.isNotEmpty || b.isNotEmpty),
    'Indica el nombre y al menos un apellido.',
  );
  final words = n.split(' ');
  if (words.length > 1 && _omit.contains(words.first)) {
    words.removeAt(0);
  }
  final short = _letters(words.join(' '));
  String start;
  if (a.isEmpty || b.isEmpty) {
    start = _take(a + b, 2) + _take(short, 2);
  } else if (a.replaceAll(' ', '').length <= 2) {
    start = a[0] + b[0] + _take(short, 2);
  } else {
    final vowel =
        RegExp('[AEIOU]')
            .firstMatch(a.split(' ').first.substring(1))
            ?.group(0) ??
        'X';
    start = a[0] + vowel + b[0] + _take(short, 1);
  }
  if (_reserved.contains(start)) start = "${start.substring(0, 3)}X";
  final iso = birth.trim().split('/').reversed.join('-');
  final date = DateTime.tryParse(iso);
  require(
    RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(iso) &&
        date != null &&
        date.toIso8601String().startsWith(iso),
    'Usa una fecha válida en formato DD/MM/AAAA o AAAA-MM-DD.',
  );
  final result =
      start +
      iso.substring(2).replaceAll('-', '') +
      _homonym([p, m, n].where((x) => x.isNotEmpty).join(' '));
  return result + rfcDigit(result);
}
