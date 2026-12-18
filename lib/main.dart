import 'package:material_ui/material_ui.dart';

import 'features/solicitud.dart';
import 'features/form.dart';

void main() => runApp(const MyApp());
const options = [
  (
    'Generar e.firma',
    'Crea tu llave privada y requerimiento .req',
    Icons.note_add_outlined,
  ),
  (
    'Renovar e.firma',
    'Para e.firma vigente de persona física o moral',
    Icons.autorenew,
  ),
  (
    'Persona moral',
    'E.firma vencida y mismo representante legal',
    Icons.business_outlined,
  ),
  (
    'Sellos digitales',
    'Solicita CSD para una o varias sucursales',
    Icons.storefront_outlined,
  ),
  (
    'Enviar renovación',
    'Presenta un .ren existente en CertiSAT',
    Icons.open_in_new,
  ),
  (
    'Revocar certificado',
    'Consulta el trámite en CertiSAT',
    Icons.gpp_bad_outlined,
  ),
  (
    'Renovación con SAT ID',
    'Genera el .req después de recibir autorización',
    Icons.verified_user_outlined,
  ),
];

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Certifica local',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff006859)),
      scaffoldBackgroundColor: const Color(0xfff4f6f5),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(),
      ),
    ),
    home: const Home(),
  );
}

class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 910),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: Color(0xff006859)),
                    SizedBox(width: 8),
                    Text(
                      'CERTIFICA LOCAL',
                      style: TextStyle(
                        letterSpacing: 2,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                Text(
                  '¿Qué trámite necesitas?',
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Versión experimental no oficial. Usa datos de prueba. Las llaves se procesan en este dispositivo.',
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, size) => Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final (i, item) in options.indexed)
                        SizedBox(
                          width: size.maxWidth >= 720
                              ? (size.maxWidth - 12) / 2
                              : size.maxWidth,
                          child: Card(
                            margin: EdgeInsets.zero,
                            color: Colors.white,
                            elevation: 0,
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      Workflow(FlowType.values[i], item.$1),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 24,
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: const Color(0xffd8f2e9),
                                      child: Icon(
                                        item.$3,
                                        color: const Color(0xff065648),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.$1,
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(item.$2),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Generar los archivos no completa el trámite. La emisión y la revocación corresponden al SAT.',
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
