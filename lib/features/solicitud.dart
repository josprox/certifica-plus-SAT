import 'dart:convert';

import 'package:archive/archive.dart';

import '../core/crypto/certifica.dart';
import '../core/crypto/der.dart';
import '../core/crypto/keys.dart';
import '../core/crypto/verify.dart';
import '../core/validators/rules.dart';

enum FlowType { alta, renovar, moral, sellos, enviar, revocar, satId }

typedef Branch = ({String name, String password, String confirmation});
typedef Outputs = Map<String, Bytes>;
Bytes bundle(Outputs files) {
  final archive = Archive();
  files.forEach((name, data) => archive.addFile(ArchiveFile.bytes(name, data)));
  return ZipEncoder().encodeBytes(archive);
}

class Job {
  final FlowType type;
  final String rfc,
      curp,
      representative,
      mail,
      password,
      confirmation,
      current,
      hint,
      secondHint;
  final Bytes? certificate, signer, privateKey;
  final List<Branch> branches;
  const Job(
    this.type, {
    this.rfc = '',
    this.curp = '',
    this.representative = '',
    this.mail = '',
    this.password = '',
    this.confirmation = '',
    this.current = '',
    this.hint = '',
    this.secondHint = '',
    this.certificate,
    this.signer,
    this.privateKey,
    this.branches = const [],
  });
  Outputs run() {
    final seals = type == FlowType.sellos,
        first = type == FlowType.alta || type == FlowType.satId,
        legal = type == FlowType.moral;
    require(
      first || seals || legal || type == FlowType.renovar,
      'Trámite en CertiSAT.',
    );
    require(
      first || certificate != null,
      'Selecciona el certificado .cer del titular.',
    );
    final owner = first ? null : Certificate(certificate!);
    final tax = owner?.rfc ?? rfc;
    final personal = tax.length == 12 ? '' : (owner?.curp ?? curp);
    if (type == FlowType.satId) {
      require(
        tax.length == 13,
        'SAT ID requiere el RFC de una persona física.',
      );
    }
    if (owner != null) {
      validatePeriod(
        start: owner.start,
        end: owner.end,
        now: DateTime.now(),
        company: tax.length == 12,
        representative: legal,
        seals: seals,
      );
    }
    final rep = owner?.representative ?? representative;
    require(validRfc(tax), 'Verifica el RFC y su fecha.');
    require(
      tax.length != 13 || validCurp(personal),
      'Verifica la CURP y su fecha.',
    );
    require(
      rep.isEmpty && tax.length == 13 || rep.length == 13 && validRfc(rep),
      'Se requiere el RFC de una persona física como representante.',
    );
    require(
      !legal || tax.length == 12,
      'El titular debe ser una persona moral.',
    );
    if (seals) {
      validateBranches(branches.map((b) => b.name).toList());
      for (final b in branches) {
        validatePassword(b.password, b.confirmation);
      }
      require(
        owner!.name.isNotEmpty,
        'El certificado no contiene el nombre del titular.',
      );
    } else {
      require(validEmail(mail), 'Revisa el correo electrónico.');
      validatePassword(password, confirmation);
      require(
        secondHint.isEmpty || hint.isNotEmpty && hint != secondHint,
        'Escribe primero la pista 1 y utiliza pistas diferentes.',
      );
      for (final h in [hint, secondHint]) {
        require(
          !h.toLowerCase().contains(password.toLowerCase()),
          'La pista no puede contener la contraseña.',
        );
      }
    }
    require(
      !legal || signer != null,
      'Selecciona el certificado del representante legal.',
    );
    final signing = legal ? Certificate(signer!) : owner;
    if (legal) {
      require(
        signing!.rfc == rep &&
            (owner!.otherCurp.isEmpty || owner.otherCurp == signing.curp),
        'El representante no coincide con el certificado del titular.',
      );
    }
    require(
      !seals && !legal || signing!.valid,
      'El certificado del firmante está fuera de vigencia.',
    );
    require(
      first || privateKey != null && current.isNotEmpty,
      'Selecciona la llave .key e ingresa su contraseña actual.',
    );
    final original = first ? null : decryptKey(privateKey!, current);
    if (original != null) signing!.matchKey(original);
    final now = DateTime.now(), suffix = '${tax}_${stamp(now)}';
    final identity = rep.isEmpty ? tax : '$tax / $rep';
    final serialValue = rep.isEmpty
        ? personal
        : '$personal / ${owner?.otherCurp ?? ''}';
    final result = <String, Bytes>{};
    if (seals) {
      final requests = <String, Bytes>{};
      for (final b in branches) {
        final key = generateKey();
        final base = 'CSD_${branchFile(b.name)}_$suffix';
        requests['${base}s.req'] = request(
          key,
          identity,
          serialValue,
          '',
          branch: b.name,
          name: owner!.name,
        );
        result['$base.key'] = checkedKey(
          key,
          b.password,
          requests['${base}s.req']!,
        );
      }
      result['CSD_$suffix.sdg'] = checkedEnvelope(
        signing!,
        original!,
        bundle(requests),
        now,
      );
    } else {
      final key = generateKey();
      final csr = request(key, identity, serialValue, mail);
      result['Claveprivada_FIEL_$suffix.key'] = checkedKey(key, password, csr);
      if (first) {
        result['Requerimiento_FIEL_$suffix.req'] = csr;
      } else {
        result['Renovacion_FIEL_$suffix.ren'] = checkedEnvelope(
          signing!,
          original!,
          csr,
          now,
        );
      }
      if (hint.isNotEmpty || secondHint.isNotEmpty) {
        result['Pistas_FIEL_$suffix.txt'] = utf8.encode(
          'Pista1: $hint${secondHint.isEmpty ? '' : '\r\nPista2: $secondHint'}',
        );
      }
    }
    return result;
  }
}

Outputs process(Job job) => job.run();
