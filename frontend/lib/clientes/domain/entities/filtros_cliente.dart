/// Cada uno de los filtros que acepta el servidor.
enum CampoFiltro { numeroCuenta, correo, rfc, curp, desde, hasta }

/// Filtros que el servidor aplica a la consulta de clientes (`POST /clientes/consultar`).
/// Todos son opcionales y se combinan con "y". RFC, CURP y correo coinciden exactos;
/// el número de cuenta son sus 18 dígitos; las fechas son del alta del cliente.
class FiltrosCliente {
  const FiltrosCliente({
    this.rfc,
    this.curp,
    this.correo,
    this.numeroCuenta,
    this.desde,
    this.hasta,
  });

  final String? rfc;
  final String? curp;
  final String? correo;
  final String? numeroCuenta;
  final DateTime? desde;
  final DateTime? hasta;

  /// Los filtros que hay puestos, en el orden en que se muestran.
  Map<CampoFiltro, Object> get puestos => {
    CampoFiltro.numeroCuenta: ?numeroCuenta,
    CampoFiltro.correo: ?correo,
    CampoFiltro.rfc: ?rfc,
    CampoFiltro.curp: ?curp,
    CampoFiltro.desde: ?desde,
    CampoFiltro.hasta: ?hasta,
  };

  int get cantidad => puestos.length;

  bool get vacio => puestos.isEmpty;

  /// Los mismos filtros sin [campo].
  FiltrosCliente sin(CampoFiltro campo) => FiltrosCliente(
    rfc: campo == CampoFiltro.rfc ? null : rfc,
    curp: campo == CampoFiltro.curp ? null : curp,
    correo: campo == CampoFiltro.correo ? null : correo,
    numeroCuenta: campo == CampoFiltro.numeroCuenta ? null : numeroCuenta,
    desde: campo == CampoFiltro.desde ? null : desde,
    hasta: campo == CampoFiltro.hasta ? null : hasta,
  );

  Map<String, Object> toJson() => {
    'rfc': ?rfc,
    'curp': ?curp,
    'correo': ?correo,
    'numeroCuenta': ?numeroCuenta,
    if (desde != null) 'desde': _fechaIso(desde!),
    if (hasta != null) 'hasta': _fechaIso(hasta!),
  };

  static String _fechaIso(DateTime f) =>
      '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';
}
