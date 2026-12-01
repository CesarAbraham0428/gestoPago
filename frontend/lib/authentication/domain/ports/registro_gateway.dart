/// Puerto de salida para crear la cuenta de un usuario nuevo. El servidor crea
/// el cliente, su domicilio, su acceso y su cuenta bancaria con saldo cero; las
/// reglas reales (duplicados, edad, contraseña) se validan allá.
abstract interface class RegistroGateway {
  /// Registra al cliente con el cuerpo que espera `POST /clientes`. [tokenCorreo]
  /// es la prueba de que el correo es suyo (ver [verificarCodigoCorreo]).
  Future<void> registrar(Map<String, Object?> datos, String tokenCorreo);

  /// Manda al [correo] un código de 6 dígitos para comprobar que es de quien se registra.
  Future<void> enviarCodigoCorreo(String correo);

  /// Canjea el [codigo] recibido por el token que exige [registrar].
  Future<String> verificarCodigoCorreo(String correo, String codigo);

  /// Pregunta cuáles de los datos únicos ya pertenecen a otra cuenta. [datos]
  /// usa los nombres de la API (`curp`, `rfc`, `telefonoMovil`,
  /// `telefonoAlternativo` —no debe ser el móvil de otra cuenta—,
  /// `correoElectronico`); devuelve los nombres de los repetidos.
  Future<List<String>> repetidos(Map<String, String> datos);
}
