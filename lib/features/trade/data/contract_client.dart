import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../domain/vucem.dart';

class ContractClient {
  const ContractClient({this.factory = http.Client.new});
  final http.Client Function() factory;
  Future<TradeContract> fetch(TradeService service) async {
    final client = factory();
    try {
      return await _read(client, service).timeout(const Duration(seconds: 40));
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'No se pudo consultar VUCEM. Puedes importar el WSDL guardado.',
      );
    } finally {
      client.close();
    }
  }

  Future<TradeContract> _read(http.Client client, TradeService service) async {
    final request = http.Request('GET', service.wsdl)..followRedirects = false;
    final r = await client.send(request);
    if (r.statusCode != 200) {
      throw FormatException(
        'VUCEM respondió HTTP ${r.statusCode}. Puedes importar el contrato guardado.',
      );
    }
    final data = BytesBuilder(copy: false);
    await for (final chunk in r.stream) {
      if (data.length + chunk.length > 2097152) {
        throw const FormatException('El contrato supera 2 MB.');
      }
      data.add(chunk);
    }
    return parseContract((service, data.takeBytes()));
  }
}
