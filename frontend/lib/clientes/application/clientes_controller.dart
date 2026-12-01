import 'package:flutter/foundation.dart';

import '../../core/error/app_exception.dart';
import '../domain/entities/cliente_admin.dart';
import '../domain/entities/filtros_cliente.dart';
import '../domain/ports/clientes_repository.dart';

enum EstadoClientes { inicial, cargando, listo, error }

enum FiltroEstadoCliente { todos, activos, inactivos }

/// Casos de uso del panel de clientes: listar, buscar, filtrar y activar o
/// desactivar la cuenta de un cliente o una de sus cuentas bancarias. También sabe si el usuario es
/// administrador, que es lo que decide si el menú ofrece la sección.
class ClientesController extends ChangeNotifier {
  ClientesController(this._repositorio);

  final ClientesRepository _repositorio;

  EstadoClientes _estado = EstadoClientes.inicial;
  List<ClienteAdmin> _clientes = const [];
  String? _error;
  bool? _esAdministrador;
  String _texto = '';
  FiltroEstadoCliente _filtro = FiltroEstadoCliente.todos;
  FiltrosCliente _filtrosServidor = const FiltrosCliente();
  int? _cambiandoId;
  String? _cambiandoCuenta;

  EstadoClientes get estado => _estado;
  String? get error => _error;
  FiltroEstadoCliente get filtro => _filtro;

  /// `null` mientras no se sabe (o si la consulta falló): el menú no lo ofrece.
  bool? get esAdministrador => _esAdministrador;

  /// Filtros que se envían al servidor al listar (el texto y el estado se aplican aquí).
  FiltrosCliente get filtrosServidor => _filtrosServidor;

  /// Cliente cuyo cambio de estado está en curso.
  int? get cambiandoId => _cambiandoId;

  /// Número de la cuenta bancaria cuyo cambio de estado está en curso.
  String? get cambiandoCuenta => _cambiandoCuenta;

  int get total => _clientes.length;

  int get activos => _clientes.where((c) => c.activo).length;

  ClienteAdmin? porId(int id) {
    for (final c in _clientes) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Clientes que cumplen la búsqueda y el filtro, ordenados por nombre.
  List<ClienteAdmin> get visibles {
    final texto = _texto.trim().toLowerCase();
    final lista = _clientes.where((c) {
      if (_filtro == FiltroEstadoCliente.activos && !c.activo) return false;
      if (_filtro == FiltroEstadoCliente.inactivos && c.activo) return false;
      return texto.isEmpty ||
          c.nombre.toLowerCase().contains(texto) ||
          c.correo.toLowerCase().contains(texto) ||
          c.perfil.rfc.toLowerCase().contains(texto);
    }).toList();
    lista.sort(
      (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
    );
    return lista;
  }

  void buscar(String texto) {
    _texto = texto;
    notifyListeners();
  }

  void filtrar(FiltroEstadoCliente filtro) {
    _filtro = filtro;
    notifyListeners();
  }

  /// Consulta el rol al iniciar sesión. Si falla queda sin saberse y la sección
  /// no se ofrece; el servidor rechaza de todos modos lo que no corresponda.
  Future<void> detectarRol() async {
    try {
      _esAdministrador = await _repositorio.esAdministrador();
    } on Object {
      _esAdministrador = null;
    }
    notifyListeners();
  }

  /// Pide al servidor solo los clientes que cumplen [filtros].
  Future<void> aplicarFiltros(FiltrosCliente filtros) {
    _filtrosServidor = filtros;
    return cargar(forzar: true);
  }

  Future<void> cargar({bool forzar = false}) async {
    if (_estado == EstadoClientes.cargando) return;
    if (_estado == EstadoClientes.listo && !forzar) return;
    _estado = EstadoClientes.cargando;
    _error = null;
    notifyListeners();
    try {
      _clientes = await _repositorio.listar(filtros: _filtrosServidor);
      _estado = EstadoClientes.listo;
    } on AppException catch (e) {
      _estado = EstadoClientes.error;
      _error = e.message;
    } on Object {
      _estado = EstadoClientes.error;
      _error = 'No pudimos cargar los clientes.';
    }
    notifyListeners();
  }

  /// Activa o desactiva la cuenta de [cliente]. Devuelve null si salió bien o el
  /// mensaje de error. Al terminar recarga la lista: desactivar también
  /// desactiva las cuentas bancarias del cliente y eso debe verse.
  Future<String?> cambiarEstado(ClienteAdmin cliente, {required bool activo}) =>
      _cambiar(
        () =>
            _repositorio.cambiarEstado(rfc: cliente.perfil.rfc, activo: activo),
        'No pudimos cambiar el estado de la cuenta.',
        clienteId: cliente.id,
      );

  /// Activa o desactiva una cuenta bancaria sin tocar el acceso de su cliente.
  /// Devuelve null si salió bien o el mensaje de error.
  Future<String?> cambiarEstadoCuenta(
    String numeroCuenta, {
    required bool activa,
  }) => _cambiar(
    () => _repositorio.cambiarEstadoCuenta(
      numeroCuenta: numeroCuenta,
      activa: activa,
    ),
    'No pudimos cambiar el estado de la cuenta bancaria.',
    cuenta: numeroCuenta,
  );

  /// Abona [monto] pesos a una cuenta bancaria y recarga para mostrar el saldo
  /// nuevo. Devuelve null si salió bien o el mensaje de error.
  Future<String?> depositar(String numeroCuenta, {required int monto}) =>
      _cambiar(
        () => _repositorio.depositar(numeroCuenta: numeroCuenta, monto: monto),
        'No pudimos ingresar el dinero.',
        cuenta: numeroCuenta,
      );

  Future<String?> _cambiar(
    Future<void> Function() accion,
    String errorPorDefecto, {
    int? clienteId,
    String? cuenta,
  }) async {
    if (_cambiandoId != null || _cambiandoCuenta != null) return null;
    _cambiandoId = clienteId;
    _cambiandoCuenta = cuenta;
    notifyListeners();
    String? error;
    try {
      await accion();
    } on AppException catch (e) {
      error = e.message;
    } on Object {
      error = errorPorDefecto;
    }
    if (error == null) {
      try {
        _clientes = await _repositorio.listar(filtros: _filtrosServidor);
      } on Object {
        // El cambio ya se hizo, pero la lista mostraría el estado anterior: se pide recargarla.
        _estado = EstadoClientes.error;
        _error = 'El cambio se guardó, pero no pudimos actualizar la lista.';
      }
    }
    _cambiandoId = null;
    _cambiandoCuenta = null;
    notifyListeners();
    return error;
  }

  void limpiar() {
    _estado = EstadoClientes.inicial;
    _clientes = const [];
    _error = null;
    _esAdministrador = null;
    _texto = '';
    _filtro = FiltroEstadoCliente.todos;
    _filtrosServidor = const FiltrosCliente();
    _cambiandoId = null;
    _cambiandoCuenta = null;
    notifyListeners();
  }
}
