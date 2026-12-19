import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

enum SatResource {
  operations('69-B · Operaciones', 'AGAFF/Listado_completo_69-B.csv'),
  losses('69-B Bis · Pérdidas', 'AGGC/Listado_69_B_Bis_Completo.csv'),
  overdue('69 · Exigibles', 'AGR/Exigibles.csv'),
  finalDebts('69 · Firmes', 'AGR/Firmes.csv'),
  cancelled('69 · Cancelados', 'AGR/Cancelados.csv'),
  missing('69 · No localizados', 'AGR/No_localizados.csv'),
  sentences('69 · Sentencias', 'AGR/Sentencias.csv'),
  csd('CSD sin efectos', 'AGR/CSDsinefectos.csv'),
  publicEntities(
    'Entes públicos omisos',
    'AGR/EntespublicosydeGobiernoomisos.csv',
  ),
  reduction('Reducciones Art. 74', 'AGR/ReduccionArt74CFF.csv'),
  remission146(
    'Condonados Art. 146-B',
    'Cifras_SAT/Indef/Condonadosart146BCFF.csv',
  ),
  reduction21('Reducción Art. 21', 'Cifras_SAT/Indef/Condonadosart21CFF.csv'),
  decree('Condonados por decreto', 'Cifras_SAT/Indef/CondonadosporDecreto.csv'),
  historicRemission(
    'Condonados 2007–2015',
    'Cifras_SAT/Indef/Condonados_07_15.csv',
  ),
  historicCancellation(
    'Cancelados 2007–2015',
    'Cifras_SAT/Indef/Cancelados_07_15.csv',
  ),
  investment(
    'Retorno de inversiones',
    'Cifras_SAT/Indef/Retornoinversiones.csv',
  ),
  cfdi('CFDI 4.0', '4/cfdv40.xsd'),
  catalog('Catálogos CFDI', 'catalogos/catCFDI.xsd'),
  trade('Comercio exterior 2.0', 'ComercioExterior20/ComercioExterior20.xsd'),
  chain('Cadena original 4.0', '4/cadenaoriginal_4_0/cadenaoriginal_4_0.xslt');

  const SatResource(this.label, this.path);
  final String label, path;
  bool get isList => path.endsWith('.csv');
  String get filename => path.split('/').last;
  Uri get uri => isList
      ? Uri.https(
          'wu1agsprosta001.blob.core.windows.net',
          '/agsc-publicaciones/Datos_abiertos/${path.startsWith("Cifras_SAT/") ? path : "Documents_$path"}',
        )
      : Uri.https('www.sat.gob.mx', '/sitio_internet/cfd/$path');
}

class PublicFiles {
  const PublicFiles({this.factory = http.Client.new});
  final http.Client Function() factory;
  static const limit = 32 * 1024 * 1024;
  Future<Uint8List> download(SatResource resource) async {
    final client = factory();
    try {
      return await _get(resource, client).timeout(const Duration(seconds: 60));
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'No se pudo descargar el recurso. Revisa tu conexión o importa el archivo oficial.',
      );
    } finally {
      client.close();
    }
  }

  Future<Uint8List> _get(SatResource resource, http.Client client) async {
    final response = await client.send(
      http.Request('GET', resource.uri)..followRedirects = false,
    );
    if (response.statusCode != 200) {
      throw const FormatException('El recurso oficial no está disponible.');
    }
    final data = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (data.length + chunk.length > limit) {
        throw const FormatException('El recurso supera 32 MB.');
      }
      data.add(chunk);
    }
    final bytes = data.takeBytes();
    final start = latin1.decode(bytes.take(4096).toList());
    if (resource.isList
        ? !start.contains('RFC')
        : !start.contains(
            resource == SatResource.chain ? ':stylesheet' : ':schema',
          )) {
      throw const FormatException(
        'El contenido recibido no coincide con el formato esperado.',
      );
    }
    return bytes;
  }
}
