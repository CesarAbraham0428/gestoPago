import '../../../core/error/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../core/error/mensajes_usuario.dart';
import '../../domain/ports/registro_gateway.dart';

/// Adaptador HTTP del puerto [RegistroGateway] (ruta pública, sin token).
///
/// POST /clientes/correo/codigo {correoElectronico}
///   200 -> código de 6 dígitos enviado al correo · 409 el correo ya tiene cuenta ·
///   429 espera entre reenvíos o demasiadas solicitudes · 502 no se pudo enviar
///
/// POST /clientes/correo/verificar {correoElectronico, codigo}
///   200 -> {token} (prueba de que el correo es del solicitante) ·
///   401 código incorrecto, vencido o con demasiados intentos
///
/// POST /clientes {datos personales, empresa, domicilio, correoElectronico, password}
///   + cabecera X-Verificacion-Correo con el token anterior
///   201 -> cliente creado con su cuenta bancaria en saldo 0
///   400 datos inválidos o correo sin verificar · 409 CURP, RFC, teléfono o correo ya
///   registrados (el mensaje nombra cuáles) · 429 demasiados registros
///
/// POST /clientes/disponibilidad {curp?, rfc?, telefonoMovil?, correoElectronico?}
///   200 -> {duplicados: [nombres de los campos que ya tienen cuenta]}
class ApiRegistroGateway implements RegistroGateway {
  ApiRegistroGateway(this._api);
  final ApiClient _api;

  @override
  Future<void> registrar(Map<String, Object?> datos, String tokenCorreo) async {
    await _api.post(
      '/clientes',
      body: datos,
      authenticated: false,
      headers: {'X-Verificacion-Correo': tokenCorreo},
    );
  }

  @override
  Future<void> enviarCodigoCorreo(String correo) async {
    await _api.post(
      '/clientes/correo/codigo',
      body: {'correoElectronico': correo},
      authenticated: false,
    );
  }

  @override
  Future<String> verificarCodigoCorreo(String correo, String codigo) async {
    final r = await _api.post(
      '/clientes/correo/verificar',
      body: {'correoElectronico': correo, 'codigo': codigo},
      authenticated: false,
    );
    final token = r.dataAsMap['token'];
    if (token is! String || token.isEmpty) {
      throw const ConexionException(MensajesUsuario.respuestaInvalida);
    }
    return token;
  }

  @override
  Future<List<String>> repetidos(Map<String, String> datos) async {
    final r = await _api.post(
      '/clientes/disponibilidad',
      body: datos,
      authenticated: false,
    );
    final lista = r.dataAsMap['duplicados'];
    return lista is List ? [for (final n in lista) n.toString()] : const [];
  }
}
