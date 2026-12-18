import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/crypto/der.dart';
import '../domain/request.dart';
import '../application/generate.dart';
import 'files.dart' as files;

enum Portal {
  certisat('https://aplicacionesc.mat.sat.gob.mx/certisat/'),
  satId('https://satid.sat.gob.mx/'),
  official('https://portalsat.plataforma.sat.gob.mx/certifica/');

  final String address;
  const Portal(this.address);
  Future<void> open() async {
    if (!await launchUrl(
      Uri.parse(address),
      mode: LaunchMode.externalApplication,
    )) {
      throw FormatException('No se pudo abrir $address');
    }
  }
}

class LocalServices {
  const LocalServices();
  Future<Bytes?> choose(String ext) => files.choose(ext);
  Future<void> save(String name, Bytes value) => files.save(name, value);
  Future<void> validate(Job request) async {
    if (request.first) {
      request.validateIdentity();
    } else {
      await compute(checkIdentity, request);
    }
  }

  Future<Outputs> generate(Job request) => compute(process, request);
  Future<void> open(Portal site) => site.open();
}
