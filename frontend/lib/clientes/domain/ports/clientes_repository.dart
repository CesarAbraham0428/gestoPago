import '../entities/cliente_admin.dart';
import '../entities/filtros_cliente.dart';

/// Puerto de salida: administración de clientes (solo para administradores).
abstract interface class ClientesRepository {
  /// Si el usuario autenticado tiene el rol de administrador.
  Future<bool> esAdministrador();

  /// Los clientes de la aplicación que cumplen [filtros], excepto el usuario autenticado.
  Future<List<ClienteAdmin>> listar({
    FiltrosCliente filtros = const FiltrosCliente(),
  });

  /// Activa o desactiva la cuenta del cliente con [rfc].
  Future<void> cambiarEstado({required String rfc, required bool activo});

  /// Activa o desactiva una cuenta bancaria; el cliente conserva su acceso.
  Future<void> cambiarEstadoCuenta({
    required String numeroCuenta,
    required bool activa,
  });

  /// Abona [monto] pesos al saldo de la cuenta bancaria (solo administradores).
  Future<void> depositar({required String numeroCuenta, required int monto});
}
