import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';

import '../../../core/crypto/certifica.dart';
import '../../../core/crypto/verify.dart';
import '../../../core/validators/rules.dart';
import 'certificate_period.dart';

const _digest =
    '43df4f78d139f7bd532590926a04de414c11b81e80e28a90769c3de35928f7c2';
typedef Reference = ({
  PublicCertificate ca,
  PublicCertificate root,
  String rootLabel,
  bool test,
  String label,
});

class IssuerReferences {
  final List<Reference> _refs = [];
  IssuerReferences(String source) {
    if (sha256.convert(utf8.encode(source)).toString() != _digest) {
      throw const FormatException(
        'El catálogo local de autoridades cambió. No se puede usar.',
      );
    }
    for (final item in jsonDecode(source)) {
      final ca = PublicCertificate(base64Decode(item['der']));
      final root = PublicCertificate(base64Decode(item['root']));
      if (!signedByReference(ca, root)) {
        throw const FormatException(
          'La autoridad intermedia no corresponde a la raíz local.',
        );
      }
      _refs.add((
        ca: ca,
        root: root,
        rootLabel: item['rootLabel'] as String,
        test: item['test'] as bool,
        label: item['label'] as String,
      ));
    }
  }
  Reference? match(PublicCertificate leaf) {
    for (final ref in _refs) {
      if (signedByReference(leaf, ref.ca)) {
        return ref;
      }
    }
    return null;
  }

  List<String> inspect(XmlElement node, {Uint8List? stampCertificate}) {
    final result = <String>[];
    try {
      final encoded = (node.getAttribute('Certificado') ?? '').replaceAll(
        RegExp(r'\s'),
        '',
      );
      if (stampCertificate == null && encoded.isEmpty) {
        return ['Sin certificado del emisor.'];
      }
      if (stampCertificate == null && encoded.length > 90000) {
        return ['Certificado demasiado grande.'];
      }
      final cert = PublicCertificate(stampCertificate ?? base64Decode(encoded));
      if (stampCertificate == null) {
        final emitters = node.findElements(
          'Emisor',
          namespaceUri: node.name.namespaceUri,
        );
        final attr = node.name.local == 'Retenciones' ? 'RfcE' : 'Rfc';
        final issuer = emitters.length == 1
            ? emitters.single.getAttribute(attr)
            : null;
        if (!validRfc(cert.rfc) || issuer == null || !validRfc(issuer)) {
          result.add(
            'No se pudo comparar el RFC del emisor y el del certificado.',
          );
        } else {
          result.add(
            issuer == cert.rfc
                ? 'El RFC del emisor coincide con el certificado.'
                : 'El RFC del emisor difiere del certificado.',
          );
        }
      } else {
        result.add(
          pacNotice(
            cert.subject['2.5.4.11'],
            node.getAttribute('RfcProvCertif'),
          ),
        );
      }
      final ref = match(cert);
      final period = [
        cert,
        if (ref != null) ...[ref.ca, ref.root],
      ];
      final start = period
          .map((e) => e.start)
          .reduce((a, b) => a.isAfter(b) ? a : b);
      final end = period
          .map((e) => e.end)
          .reduce((a, b) => a.isBefore(b) ? a : b);
      final date = node.getAttribute(
        stampCertificate != null
            ? 'FechaTimbrado'
            : node.name.local == 'Retenciones'
            ? 'FechaExp'
            : 'Fecha',
      );
      result.add(periodNotice(date, start, end, chain: ref != null));
      if (ref == null) {
        result.add('Autoridad emisora fuera del catálogo local.');
      } else if (ref.test) {
        result.add(
          'Certificado de prueba · ${ref.label} → ${ref.rootLabel}. Sin validez para producción.',
        );
      } else {
        result.add(
          'Firmas verificadas hasta la raíz local · ${ref.label} → ${ref.rootLabel}.',
        );
      }
    } catch (_) {
      result.add(
        'No se pudo verificar la firma del certificado con las referencias locales.',
      );
    }
    return result;
  }
}
