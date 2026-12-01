import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../authentication/infraestructure/ui/login_page.dart';
import '../authentication/infraestructure/ui/registro_page.dart';
import '../clientes/infraestructure/ui/clientes_page.dart';
import '../notificaciones/infraestructure/ui/notificaciones_page.dart';
import '../pagos/infraestructure/ui/historial_page.dart';
import '../pagos/infraestructure/ui/panel_compra.dart';
import '../perfil/infraestructure/ui/perfil_page.dart';
import '../productos/infraestructure/ui/catalogo_page.dart';
import 'dependencias.dart';
import 'shell_comun.dart';

/// Rutas de la aplicación. El control de acceso está en [redirect]: sin sesión
/// solo se puede ver el login; con sesión, el login redirige al catálogo.
GoRouter crearRouter(Dependencias deps, ConstructorShell shell) {
  return GoRouter(
    initialLocation: '/catalogo',
    refreshListenable: Listenable.merge([deps.sesion, deps.clientes]),
    redirect: (context, state) {
      final enAcceso =
          state.uri.path == '/login' || state.uri.path == '/registro';
      if (!deps.sesion.autenticado) return enAcceso ? null : '/login';
      if (enAcceso || state.uri.path == '/') return '/catalogo';
      // Solo se expulsa a quien se sabe que no es administrador; mientras se consulta el rol, se deja pasar.
      if (state.uri.path.startsWith('/clientes') &&
          deps.clientes.esAdministrador == false) {
        return '/catalogo';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginPage(
          sesion: deps.sesion,
          alCrearCuenta: () => context.go('/registro'),
        ),
      ),
      GoRoute(
        path: '/registro',
        builder: (context, state) => RegistroPage(
          registro: deps.registro,
          catalogos: deps.catalogos,
          codigosPostales: deps.codigosPostales,
          alVolver: () => context.go('/login'),
        ),
      ),
      ShellRoute(
        builder: shell,
        routes: [
          GoRoute(
            path: '/catalogo',
            builder: (context, state) => _catalogo(deps, null),
            routes: [
              GoRoute(
                path: ':clave',
                builder: (context, state) =>
                    _catalogo(deps, state.pathParameters['clave']),
              ),
            ],
          ),
          // Hija de /compras (como el catálogo): el detalle queda apilado sobre la
          // lista, así "atrás" vuelve a ella y la lista conserva su desplazamiento.
          GoRoute(
            path: '/compras',
            builder: (context, state) => _historial(deps, null),
            routes: [
              GoRoute(
                path: ':upc',
                builder: (context, state) =>
                    _historial(deps, state.pathParameters['upc']),
              ),
            ],
          ),
          GoRoute(
            path: '/notificaciones',
            builder: (context, state) => NotificacionesPage(
              controller: deps.notificaciones,
              // push: "atrás" desde la compra vuelve a las notificaciones.
              alVerCompra: (upc) {
                // El aviso puede ser de un pago que la lista aún no refleja.
                unawaited(deps.historial.recargar(silencioso: true));
                context.push('/compras/$upc');
              },
            ),
          ),
          GoRoute(
            path: '/perfil',
            builder: (context, state) => PerfilPage(
              controller: deps.perfil,
              catalogos: deps.catalogos,
              codigosPostales: deps.codigosPostales,
              alCambiarPassword: () => deps.sesion.cerrarSesion(
                aviso: 'Contraseña actualizada. Inicia sesión con la nueva.',
              ),
            ),
          ),
          GoRoute(
            path: '/cuentas',
            builder: (context, state) =>
                CuentasBancariasPage(controller: deps.perfil),
          ),
          GoRoute(
            path: '/clientes',
            builder: (context, state) => _clientes(deps, null),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    _clientes(deps, int.tryParse(state.pathParameters['id']!)),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

Widget _catalogo(Dependencias deps, String? clave) {
  return Builder(
    builder: (context) => CatalogoPage(
      controller: deps.catalogo,
      claveSeleccionada: clave,
      alSeleccionar: (c) => context.go('/catalogo/$c'),
      alVolver: () => context.go('/catalogo'),
      construirAccionCompra: (context, producto) => PanelCompra(
        producto: producto,
        cuentas: deps.cuentas,
        pagos: deps.pagos,
        realizarCompra: deps.realizarCompra,
        alConfirmarCompra: deps.historial.recargar,
        alVerHistorial: () => context.go('/compras'),
      ),
    ),
  );
}

Widget _clientes(Dependencias deps, int? id) {
  return Builder(
    builder: (context) => ClientesPage(
      controller: deps.clientes,
      idSeleccionado: id,
      alSeleccionar: (i) => context.go('/clientes/$i'),
      alVolver: () => context.go('/clientes'),
    ),
  );
}

Widget _historial(Dependencias deps, String? upc) {
  return Builder(
    builder: (context) => HistorialPage(
      controller: deps.historial,
      referenciaSeleccionada: upc,
      alSeleccionar: (u) => context.go('/compras/$u'),
    ),
  );
}
