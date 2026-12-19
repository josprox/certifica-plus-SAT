import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../shared/components.dart';
import '../certifica/data/services.dart';

const answers = [
  (
    '¿Qué cambia al activar Sandbox?',
    'El switch afecta a CFDI y Datos. En Datos activa ejemplos locales sin envíos. Cada inicio abre en producción con el SAT. Activa Sandbox para consultar en SW Sapien. En web puedes reproducir respuestas guardadas. Al cambiar de ambiente se quita la factura. CertiSAT, SAT ID y los demás enlaces oficiales siempre abren sitios reales.',
  ),
  (
    '¿Qué datos se envían al consultar un CFDI?',
    'Al seleccionar el XML solo se lee en el dispositivo. En producción, al confirmar la consulta se envían ambos RFC, el total, el folio fiscal y los últimos ocho caracteres del sello. En la versión web se abre el verificador oficial sin transferir datos. La consulta de estado no valida la firma del XML.',
  ),
  (
    '¿Qué puedo hacer en producción?',
    'En CFDI puedes consultar el estado de una factura. En Datos puedes revisar sellos, cruzar listados, conciliar archivos y preparar borradores de CFDI, cancelación, DIOT y SUA. Guardar un borrador no timbra ni cancela facturas. Revisa los resultados antes de usarlos en una declaración.',
  ),
  (
    '¿Se conservan mis datos al salir?',
    'Las capturas de Datos se mantienen en memoria durante el uso de la herramienta. Guarda los archivos antes de cambiar de sección. El cierre forzado o la recarga del navegador pueden descartar la captura.',
  ),
  (
    '¿Qué tipo de renovación necesito?',
    'Si tu e.firma sigue vigente, usa Renovar e.firma. Si venció hace un año o menos, revisa SAT ID para personas físicas mayores de edad o Persona moral si conservas al mismo representante legal. Para otros casos consulta al SAT.',
  ),
  (
    '¿Cuál es la diferencia entre los archivos?',
    'El .cer identifica al titular y el .key contiene la llave privada cifrada. El .req es una solicitud, el .ren contiene una renovación firmada y el .sdg reúne solicitudes de sellos digitales.',
  ),
  (
    '¿Cómo guardo mis archivos?',
    'Descarga todos los archivos antes de salir. El ZIP de respaldo puede contener llaves y pistas. No lo presentes al SAT. Conserva una copia privada y guarda la contraseña por separado.',
  ),
  (
    '¿Puedo probar sin renovar mi e.firma?',
    'Verificar permite revisar archivos sin presentarlos. No hemos identificado un entorno público de pruebas de CertiSAT para estos trámites. Una verificación correcta no garantiza la aceptación.',
  ),
  (
    '¿Es una aplicación del SAT?',
    'Certifica es una aplicación independiente. Prepara y revisa archivos localmente. El trámite se completa en el portal oficial. La aceptación de los archivos de renovación en producción todavía no se ha comprobado.',
  ),
];

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});
  @override
  Widget build(BuildContext context) => PageBody([
    Text('Ayuda', style: context.type.headlineMedium),
    const SizedBox(height: 24),
    for (final (question, answer) in answers)
      ExpansionTile(
        title: Text(question, style: context.type.titleMedium),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(answer, style: const TextStyle(height: 1.6))],
      ),
    const SizedBox(height: 28),
    Text('Sitios oficiales', style: context.type.titleLarge),
    const SizedBox(height: 12),
    Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [
        for (final (name, site) in [
          ('CertiSAT Web', Portal.certisat),
          ('SAT ID', Portal.satId),
          ('Certifica', Portal.official),
        ])
          OutlinedButton.icon(
            onPressed: () async {
              try {
                await site.open();
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('No se pudo abrir ${site.address}')),
                  );
                }
              }
            },
            label: Text(name),
            icon: const Icon(Icons.open_in_new, size: 18),
          ),
      ],
    ),
  ], maxWidth: 790);
}
