// Rutas, avisos en tiempo real y detalles de pantalla que las demás pruebas no recorren.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app.dart';
import 'package:frontend/app/dependencias.dart';
import 'package:frontend/app/web/web_shell.dart';
import 'package:frontend/authentication/domain/entities/evento_sesion.dart';
import 'package:frontend/clientes/domain/entities/cliente_admin.dart';
import 'package:frontend/clientes/application/clientes_controller.dart';
import 'package:frontend/clientes/infraestructure/ui/clientes_page.dart';
import 'package:frontend/core/ui/monograma.dart';
import 'package:frontend/notificaciones/domain/entities/notificacion.dart';
import 'package:frontend/notificaciones/domain/ports/notificaciones_repository.dart';
import 'package:frontend/pagos/domain/entities/comprobante.dart';
import 'package:frontend/pagos/domain/entities/cuenta.dart';
import 'package:frontend/perfil/application/perfil_controller.dart';
import 'package:frontend/perfil/domain/entities/perfil.dart';
import 'package:frontend/perfil/infraestructure/ui/perfil_page.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers/falsos.dart';

class _BandejaFalsa implements NotificacionesRepository {
  _BandejaFalsa(this.lista);
  final List<Notificacion> lista;

  @override
  Future<PaginaNotificaciones> listar({required int pagina, required int tamanio}) async =>
      PaginaNotificaciones(
        elementos: lista,
        pagina: 0,
        totalPaginas: 1,
        noLeidas: lista.where((n) => !n.leida).length,
      );

  @override
  Future<void> marcarLeida(int id) async {}

  @override
  Future<void> marcarTodasLeidas() async {}
}

class _GatewayConAvisos extends GatewayFalso {
  final canal = StreamController<EventoSesion>.broadcast(); // ignore: close_sinks (se cierra en la prueba)

  @override
  Stream<EventoSesion> eventos() => canal.stream;
}

Map<String, Object?> _aviso(int id, String tipo, {String? upc}) => {
  'id': id,
  'tipo': tipo,
  'titulo': 'Aviso $id',
  'mensaje': 'Detalle $id',
  'upc': upc,
  'leida': false,
  'fecha': DateTime.now().toUtc().toIso8601String(),
};

void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  final productos = [producto('Recarga 50', 'Telcel', 1)];

  Future<Dependencias> crear({
    GatewayFalso? gateway,
    ClientesFalso? clientes,
    PerfilFalso? perfil,
    List<Notificacion> avisos = const [],
  }) async {
    final pagos = PagosFalso();
    pagos.alPagar = (_) async => Comprobante(
      estado: 'APROBADO',
      monto: 50,
      comision: 0,
      registradoEn: DateTime(2026, 3, 5),
    );
    pagos.alHistorial = (n) async => pagina([compra('U1', telefono: '5512345678')]);
    final deps = Dependencias.crear(
      autenticacion: gateway ?? GatewayFalso(),
      almacenSesion: AlmacenFalso()..guardada = sesionPrueba(),
      clientesRepositorio: clientes ?? ClientesFalso(),
      catalogoRepositorio: CatalogoFalso(() async => productos),
      catalogosRepositorio: CatalogosFalso(),
      perfilRepositorio: perfil ?? PerfilFalso(),
      notificacionesRepositorio: _BandejaFalsa(avisos),
      pagosRepositorio: pagos,
      cuentasRepositorio: CuentasFalso(
        () async => [
          const Cuenta(id: 1, numeroCuenta: '123456789012345678', saldo: 900, activa: true),
        ],
      ),
    );
    await deps.sesion.restaurar();
    return deps;
  }

  Future<void> abrir(WidgetTester tester, Dependencias deps, {Size tamano = const Size(1300, 900)}) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GestoPagoApp(dependencias: deps, shell: construirShellWeb));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester, Dependencias deps) async {
    await tester.pumpWidget(const SizedBox());
    deps.sesion.dispose();
  }

  GoRouter router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Scaffold).first));

  group('app', () {
    testWidgets('la campana abre la bandeja y desde un aviso se llega a la compra', (tester) async {
      final deps = await crear(avisos: [Notificacion.desdeJson(_aviso(1, 'PAGO_APROBADO', upc: 'U1'))!]);
      await abrir(tester, deps);

      await tester.tap(find.byTooltip('Notificaciones'));
      await tester.pumpAndSettle();
      expect(find.text('Aviso 1'), findsOneWidget);

      await tester.tap(find.text('Ver compra'));
      await tester.pumpAndSettle();
      expect(find.text('Compra confirmada'), findsOneWidget);
      await cerrar(tester, deps);
    });

    testWidgets('cada tipo de aviso en tiempo real sale como toast', (tester) async {
      final gateway = _GatewayConAvisos();
      final deps = await crear(gateway: gateway);
      await abrir(tester, deps);

      for (final (id, tipo) in [(1, 'PAGO_APROBADO'), (2, 'PAGO_RECHAZADO'), (3, 'OTRO')]) {
        gateway.canal.add((nombre: 'notificacion', datos: jsonEncode(_aviso(id, tipo))));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Aviso 1'), findsWidgets);
      expect(find.text('Aviso 2'), findsWidgets);
      expect(find.text('Aviso 3'), findsWidgets);

      await drenarToasts(tester);
      await cerrar(tester, deps);
      await gateway.canal.close();
    });

    testWidgets('cambiar la contraseña desde el perfil cierra la sesión', (tester) async {
      final perfil = PerfilFalso();
      final deps = await crear(perfil: perfil);
      await abrir(tester, deps, tamano: const Size(1000, 2400));
      router(tester).go('/perfil');
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Cambiar contraseña'));
      await tester.pumpAndSettle();
      for (final campo in ['Contraseña actual', 'Nueva contraseña', 'Confirmar contraseña']) {
        await tester.tap(find.byTooltip('Mostrar $campo'));
        await tester.pump();
        expect(find.byTooltip('Ocultar $campo'), findsOneWidget);
      }
      await tester.enterText(find.byKey(const ValueKey('pw-actual')), 'Vieja1!ab');
      await tester.enterText(find.byKey(const ValueKey('pw-nueva')), 'Nueva1!abc');
      await tester.enterText(find.byKey(const ValueKey('pw-confirmacion')), 'Nueva1!abc');
      await tester.testTextInput.receiveAction(TextInputAction.done); // "Enter" en la confirmación
      await tester.pumpAndSettle();

      expect(perfil.passwordsRecibidas, [('Vieja1!ab', 'Nueva1!abc')]);
      expect(deps.sesion.autenticado, isFalse);
      expect(find.text('Inicia sesión'), findsOneWidget);
      await drenarToasts(tester);
      await cerrar(tester, deps);
    });

    testWidgets('en pantalla angosta, Volver regresa del detalle al catálogo y a Clientes', (tester) async {
      final deps = await crear(
        clientes: ClientesFalso(admin: true, clientes: [clientePrueba(2, 'Zoe', 'Mora')]),
      );
      await deps.clientes.detectarRol();
      await abrir(tester, deps, tamano: const Size(500, 900));

      await tester.tap(find.text('Recarga 50'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver al catálogo'));
      await tester.pumpAndSettle();
      expect(find.text('Buscar por servicio o producto'), findsOneWidget);

      router(tester).go('/clientes/2');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver a clientes'));
      await tester.pumpAndSettle();
      expect(find.text('Zoe Mora Ruiz'), findsOneWidget);
      await cerrar(tester, deps);
    });

    testWidgets('las tarjetas del catálogo reaccionan al puntero', (tester) async {
      final deps = await crear();
      await abrir(tester, deps);

      final tarjeta = find.ancestor(of: find.text('Recarga 50'), matching: find.byType(InkWell)).first;
      tester.widget<InkWell>(tarjeta).onHover!(true);
      await tester.pumpAndSettle();
      tester.widget<InkWell>(tarjeta).onHover!(false);
      await tester.pumpAndSettle();
      await cerrar(tester, deps);
    });
  });

  group('Clientes', () {
    ClienteAdmin completo({required bool conCuentas}) {
      final base = perfilPrueba(telefonoAlternativo: '5587654321');
      return ClienteAdmin(
        id: 5,
        activo: true,
        fechaAlta: DateTime(2026, 1, 10),
        perfil: Perfil(
          primerNombre: base.primerNombre,
          apellidoPaterno: base.apellidoPaterno,
          apellidoMaterno: base.apellidoMaterno,
          fechaNacimiento: base.fechaNacimiento,
          curp: base.curp,
          rfc: base.rfc,
          sexo: base.sexo,
          nacionalidad: base.nacionalidad,
          correoElectronico: base.correoElectronico,
          telefonoMovil: base.telefonoMovil,
          telefonoAlternativo: base.telefonoAlternativo,
          ocupacion: base.ocupacion,
          empresa: base.empresa,
          ingresoMensual: base.ingresoMensual,
          domicilio: base.domicilio,
          cuentas: conCuentas ? base.cuentas : const [],
        ),
      );
    }

    Future<ClientesController> abrirLista(WidgetTester tester, List<ClienteAdmin> clientes, {int? id}) async {
      final c = ClientesController(ClientesFalso(admin: true, clientes: clientes));
      await c.detectarRol();
      await montar(
        tester,
        ClientesPage(controller: c, idSeleccionado: id, alSeleccionar: (_) {}, alVolver: () {}),
        tamano: const Size(900, 1200),
      );
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('el detalle muestra teléfono alterno, ingreso, domicilio y cuentas', (tester) async {
      await abrirLista(tester, [completo(conCuentas: true)], id: 5);

      expect(find.text('Calle y número'), findsOneWidget);
      expect(find.text('Reforma 10'), findsOneWidget);
      expect(find.text('06000'), findsOneWidget);
      expect(find.text('Teléfono alternativo'), findsOneWidget);
      expect(find.text('Ingreso mensual'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pestana-cuentas')));
      await tester.pumpAndSettle();
      expect(find.text('Sin cuentas bancarias registradas.'), findsNothing);
    });

    testWidgets('un cliente sin cuentas lo dice', (tester) async {
      await abrirLista(tester, [completo(conCuentas: false)], id: 5);
      await tester.tap(find.byKey(const ValueKey('pestana-cuentas')));
      await tester.pumpAndSettle();

      expect(find.text('Sin cuentas bancarias registradas.'), findsOneWidget);
    });

    testWidgets('filtro de activos, borrar búsqueda, actualizar y puntero sobre la tarjeta', (tester) async {
      await abrirLista(tester, [clientePrueba(2, 'Zoe', 'Mora'), clientePrueba(3, 'Ana', 'Pérez', activo: false)]);

      await tester.tap(find.text('Activos (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Pérez Ruiz'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zoe');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Borrar búsqueda'));
      await tester.pumpAndSettle();
      expect(find.text('Zoe Mora Ruiz'), findsOneWidget);

      final tarjeta = find.ancestor(of: find.text('Zoe Mora Ruiz'), matching: find.byType(InkWell)).first;
      tester.widget<InkWell>(tarjeta).onHover!(true);
      await tester.pumpAndSettle();

      await tester.fling(find.byType(Scrollable).first, const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Zoe Mora Ruiz'), findsOneWidget);
    });

    testWidgets('un error inesperado al cargar se informa', (tester) async {
      final falso = ClientesFalso(admin: true)..errorListar = StateError('boom');
      final c = ClientesController(falso);
      await c.cargar();

      expect(c.error, 'No pudimos cargar los clientes.');
    });
  });

  group('componentes', () {
    testWidgets('el logo cargado se pinta sobre un recuadro blanco', (tester) async {
      await montar(tester, const Monograma(nombre: 'Telcel', idServicio: 79, tamano: 40));
      final imagen = tester.widget<Image>(find.byType(Image));

      final cargado = imagen.frameBuilder!(tester.element(find.byType(Image)), const SizedBox(), 0, false);

      expect(cargado, isA<Container>());
    });

    testWidgets('el perfil muestra el segundo nombre y permite elegir estado civil', (tester) async {
      final repo = PerfilFalso(perfilPrueba(segundoNombre: 'María'));
      await montar(
        tester,
        PerfilPage(controller: PerfilController(repo), catalogos: CatalogosFalso()),
        tamano: const Size(1000, 3000),
      );
      await tester.pumpAndSettle();
      expect(find.text('Segundo nombre'), findsOneWidget);

      await tester.tap(find.text('Editar perfil'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Casado').last);
      await tester.pumpAndSettle();
      expect(find.text('Casado'), findsWidgets);
    });
  });
}
