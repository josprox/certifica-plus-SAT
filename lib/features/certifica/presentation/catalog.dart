import 'package:material_ui/material_ui.dart';

import '../domain/request.dart';

class Procedure {
  final FlowType id;
  final String title, description;
  final IconData icon;
  final Color color;
  const Procedure(this.id, this.title, this.description, this.icon, this.color);
  bool get external => id == FlowType.enviar || id == FlowType.revocar;
  String get output => switch (id) {
    FlowType.alta || FlowType.satId => '.req y .key',
    FlowType.sellos => '.sdg y .key',
    FlowType.renovar || FlowType.moral => '.ren y .key',
    _ => 'CertiSAT Web',
  };
}

const renewal = Procedure(
  FlowType.renovar,
  'Renovar e.firma',
  'Para personas físicas o morales con e.firma vigente.',
  Icons.autorenew_rounded,
  Color(0xff6842c4),
);
const procedures = [
  Procedure(
    FlowType.alta,
    'Generar e.firma',
    'Crea tu primera solicitud y llave privada.',
    Icons.note_add_outlined,
    Color(0xff7146c2),
  ),
  renewal,
  Procedure(
    FlowType.sellos,
    'Sellos digitales',
    'Solicita un CSD por sucursal para facturar.',
    Icons.storefront_rounded,
    Color(0xff037d72),
  ),
  Procedure(
    FlowType.satId,
    'Renovación con SAT ID',
    'Para personas físicas con autorización del SAT.',
    Icons.badge_outlined,
    Color(0xff295ac7),
  ),
  Procedure(
    FlowType.moral,
    'Persona moral',
    'Renueva con el mismo representante legal.',
    Icons.business_rounded,
    Color(0xffb35b16),
  ),
  Procedure(
    FlowType.enviar,
    'Enviar renovación',
    'Revisa tu archivo .ren y abre CertiSAT.',
    Icons.send_outlined,
    Color(0xff6346bc),
  ),
  Procedure(
    FlowType.revocar,
    'Revocar certificado',
    'Consulta los pasos para la revocación.',
    Icons.gpp_bad_outlined,
    Color(0xffb53461),
  ),
];
