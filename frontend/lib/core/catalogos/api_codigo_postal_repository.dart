import '../error/app_exception.dart';
import '../network/api_client.dart';
import 'codigo_postal.dart';

/// Adaptador HTTP de [CodigoPostalRepository] (ruta pública; el servidor lee el catálogo de SEPOMEX).
///
/// GET /codigos-postales/{cp}
///   200 -> datos: {codigoPostal, estado, municipio, colonias: [..]}
///   404 -> el código no existe; 502/503 -> sin servicio. En ambos casos devuelve null.
class ApiCodigoPostalRepository implements CodigoPostalRepository {
  ApiCodigoPostalRepository(this._api);
  final ApiClient _api;
  final _vistos = <String, DatosCodigoPostal>{};

  @override
  Future<DatosCodigoPostal?> consultar(String codigoPostal) async {
    final guardado = _vistos[codigoPostal];
    if (guardado != null) return guardado;
    try {
      final datos = (await _api.get('/codigos-postales/$codigoPostal'))
          .dataAsMap;
      final colonias = datos['colonias'];
      final estado = datos['estado'];
      final municipio = datos['municipio'];
      if (estado is! String || municipio is! String || colonias is! List) {
        return null;
      }
      final lista = [for (final c in colonias) c.toString()];
      if (lista.isEmpty) return null;
      return _vistos[codigoPostal] = DatosCodigoPostal(
        estado: estado,
        municipio: municipio,
        colonias: lista,
      );
    } on AppException {
      return null; // un fallo no se recuerda
    }
  }
}
