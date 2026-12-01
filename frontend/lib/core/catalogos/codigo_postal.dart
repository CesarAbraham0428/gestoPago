/// Estado, municipio y colonias que corresponden a un código postal.
class DatosCodigoPostal {
  const DatosCodigoPostal({
    required this.estado,
    required this.municipio,
    required this.colonias,
  });

  final String estado;
  final String municipio;
  final List<String> colonias;
}

abstract interface class CodigoPostalRepository {
  /// Null si el código no existe o el servicio no está disponible: el domicilio se captura a mano.
  Future<DatosCodigoPostal?> consultar(String codigoPostal);
}

/// Sin autocompletado: el domicilio se captura completo a mano.
class SinCodigosPostales implements CodigoPostalRepository {
  const SinCodigosPostales();

  @override
  Future<DatosCodigoPostal?> consultar(String codigoPostal) async => null;
}
