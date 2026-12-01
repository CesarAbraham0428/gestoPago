import 'dart:async';

import 'package:fetch_client/fetch_client.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../authentication/application/sesion_controller.dart';
import '../authentication/domain/ports/almacen_sesion.dart';
import '../authentication/domain/ports/autenticacion_gateway.dart';
import '../authentication/domain/ports/registro_gateway.dart';
import '../authentication/infraestructure/adapters/almacen_sesion_seguro.dart';
import '../authentication/infraestructure/adapters/api_autenticacion_gateway.dart';
import '../authentication/infraestructure/adapters/api_registro_gateway.dart';
import '../core/catalogos/api_catalogos_repository.dart';
import '../core/catalogos/api_codigo_postal_repository.dart';
import '../core/catalogos/catalogos.dart';
import '../core/catalogos/codigo_postal.dart';
import '../clientes/application/clientes_controller.dart';
import '../clientes/domain/ports/clientes_repository.dart';
import '../clientes/infraestructure/adapters/api_clientes_repository.dart';
import '../core/config/app_config.dart';
import '../core/network/api_client.dart';
import '../pagos/application/historial_controller.dart';
import '../pagos/application/realizar_compra.dart';
import '../pagos/domain/ports/cuentas_repository.dart';
import '../pagos/domain/ports/pagos_repository.dart';
import '../pagos/infraestructure/adapters/api_cuentas_repository.dart';
import '../pagos/infraestructure/adapters/api_pagos_repository.dart';
import '../core/ui/notificaciones.dart';
import '../notificaciones/application/notificaciones_controller.dart';
import '../notificaciones/domain/entities/notificacion.dart';
import '../notificaciones/domain/ports/notificaciones_repository.dart';
import '../notificaciones/infraestructure/adapters/api_notificaciones_repository.dart';
import '../perfil/application/perfil_controller.dart';
import '../perfil/domain/ports/perfil_repository.dart';
import '../perfil/infraestructure/adapters/api_perfil_repository.dart';
import '../productos/application/catalogo_controller.dart';
import '../productos/domain/ports/catalogo_repository.dart';
import '../productos/infraestructure/adapters/api_catalogo_repository.dart';

/// Raíz de composición: único lugar donde los puertos se conectan con sus
/// adaptadores concretos. Las dos aplicaciones usan el mismo contenedor.
class Dependencias {
  Dependencias._({
    required this.sesion,
    required this.registro,
    required this.catalogos,
    required this.codigosPostales,
    required this.catalogo,
    required this.historial,
    required this.cuentas,
    required this.pagos,
    required this.realizarCompra,
    required this.perfil,
    required this.clientes,
    required this.notificaciones,
  });

  final SesionController sesion;
  final RegistroGateway registro;
  final CatalogosRepository catalogos;
  final CodigoPostalRepository codigosPostales;
  final CatalogoController catalogo;
  final HistorialController historial;
  final CuentasRepository cuentas;
  final PagosRepository pagos;
  final RealizarCompra realizarCompra;
  final PerfilController perfil;
  final ClientesController clientes;
  final NotificacionesController notificaciones;

  /// Construye el grafo con los adaptadores HTTP y de almacenamiento reales.
  /// Los parámetros opcionales permiten sustituir adaptadores en pruebas.
  factory Dependencias.crear({
    String? apiBaseUrl,
    AutenticacionGateway? autenticacion,
    RegistroGateway? registroGateway,
    CatalogosRepository? catalogosRepositorio,
    CodigoPostalRepository? codigosPostalesRepositorio,
    AlmacenSesion? almacenSesion,
    CatalogoRepository? catalogoRepositorio,
    PagosRepository? pagosRepositorio,
    CuentasRepository? cuentasRepositorio,
    PerfilRepository? perfilRepositorio,
    ClientesRepository? clientesRepositorio,
    NotificacionesRepository? notificacionesRepositorio,
    http.Client? clienteEventos,
  }) {
    late final SesionController sesion;
    final api = ApiClient(
      baseUrl: apiBaseUrl ?? AppConfig.apiBaseUrl,
      tokenReader: () => sesion.token,
      onUnauthorized: (mensaje) => sesion.sesionInvalidada(mensaje),
      // En web, `fetch` entrega el flujo de avisos por partes; XHR esperaría a que termine.
      clienteEventos:
          clienteEventos ??
          (kIsWeb
              ? FetchClient(mode: RequestMode.cors)
              : null), // coverage:ignore-line
    );
    sesion = SesionController(
      gateway: autenticacion ?? ApiAutenticacionGateway(api),
      almacen: almacenSesion ?? AlmacenSesionSeguro(),
    );
    final pagos = pagosRepositorio ?? ApiPagosRepository(api);
    final catalogo = CatalogoController(
      catalogoRepositorio ?? ApiCatalogoRepository(api),
    );
    final historial = HistorialController(pagos);
    final perfil = PerfilController(
      perfilRepositorio ?? ApiPerfilRepository(api),
    );
    final clientes = ClientesController(
      clientesRepositorio ?? ApiClientesRepository(api),
    );

    final notificaciones = NotificacionesController(
      notificacionesRepositorio ?? ApiNotificacionesRepository(api),
      eventos: sesion.eventos,
    );
    // Cada aviso en tiempo real también sale como toast; la bandeja lo conserva.
    notificaciones.nuevas.listen(_mostrarToast);

    // Al cerrar sesión se descartan los datos del usuario anterior; al abrirla se
    // consulta su rol (menú de clientes) y se precarga el historial de compras.
    var estabaAutenticado = false;
    sesion.addListener(() {
      if (estabaAutenticado && !sesion.autenticado) {
        catalogo.limpiar();
        historial.limpiar();
        perfil.limpiar();
        clientes.limpiar();
        notificaciones.limpiar();
      } else if (!estabaAutenticado && sesion.autenticado) {
        unawaited(clientes.detectarRol());
        // Las compras se piden al iniciar sesión para que "Mis compras" abra con datos.
        unawaited(historial.recargar());
      }
      estabaAutenticado = sesion.autenticado;
    });

    return Dependencias._(
      sesion: sesion,
      registro: registroGateway ?? ApiRegistroGateway(api),
      catalogos: catalogosRepositorio ?? ApiCatalogosRepository(api),
      codigosPostales:
          codigosPostalesRepositorio ?? ApiCodigoPostalRepository(api),
      catalogo: catalogo,
      historial: historial,
      cuentas: cuentasRepositorio ?? ApiCuentasRepository(api),
      pagos: pagos,
      realizarCompra: RealizarCompra(pagos),
      perfil: perfil,
      clientes: clientes,
      notificaciones: notificaciones,
    );
  }

  static void _mostrarToast(Notificacion n) => switch (n.tipo) {
    TipoNotificacion.pagoAprobado => Notificaciones.exito(
      n.titulo,
      detalle: n.mensaje,
    ),
    TipoNotificacion.pagoRechazado => Notificaciones.error(
      n.titulo,
      detalle: n.mensaje,
    ),
    _ => Notificaciones.info(n.titulo, detalle: n.mensaje),
  };
}

/// Expone [Dependencias] al árbol de widgets.
class DependenciasScope extends InheritedWidget {
  const DependenciasScope({
    super.key,
    required this.dependencias,
    required super.child,
  });

  final Dependencias dependencias;

  static Dependencias of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<DependenciasScope>();
    assert(scope != null, 'Falta DependenciasScope sobre este widget.');
    return scope!.dependencias;
  }

  @override
  bool updateShouldNotify(DependenciasScope oldWidget) =>
      dependencias != oldWidget.dependencias;
}
