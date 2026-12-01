import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app/app.dart';
import 'package:frontend/app/dependencias.dart';
import 'package:frontend/app/mobile/mobile_shell.dart';
import 'package:frontend/app/shell_comun.dart';
import 'package:frontend/app/web/web_shell.dart';
import 'package:frontend/clientes/application/clientes_controller.dart';
import 'package:frontend/clientes/domain/entities/filtros_cliente.dart';
import 'package:frontend/clientes/infraestructure/adapters/api_clientes_repository.dart';
import 'package:frontend/clientes/infraestructure/ui/clientes_page.dart';
import 'package:frontend/core/error/app_exception.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/pagos/domain/entities/cuenta.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers/falsos.dart';

Map<String, Object?> _json(int id, {String rol = 'Cliente', bool activo = true}) => {
  'id': id,
  'primerNombre': 'Nombre$id',
  'apellidoPaterno': 'Apellido',
  'apellidoMaterno': 'Ruiz',
  'fechaNacimiento': '1990-01-01',
  'curp': 'CURP$id',
  'rfc': 'RFC$id',
  'sexo': 'Femenino',
  'nacionalidad': 'Mexicana',
  'correoElectronico': 'n$id@example.com',
  'telefonoMovil': '5512345678',
  'rol': rol,
  'activo': activo,
  'fechaCreacion': '2026-01-10T12:00:00Z',
  'cuentas': <Object>[],
};

/// Abre el separador de cuentas bancarias del detalle del cliente.
Future<void> verCuentas(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('pestana-cuentas')));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  group('ApiClientesRepository', () {
    final peticiones = <String>[];

    ApiClientesRepository crear({int totalPaginas = 2}) => ApiClientesRepository(
      ApiClient(
        baseUrl: 'http://api',
        client: MockClient((r) async {
          peticiones.add('${r.method} ${r.url.path}');
          Object? datos;
          if (r.url.path == '/usuarios/me') {
            datos = {'clienteId': 1, 'correo': 'n1@example.com'};
          } else if (r.url.path == '/clientes/consultar') {
            final cuerpo = jsonDecode(r.body) as Map<String, dynamic>;
            datos = cuerpo.containsKey('correo')
                ? {'datos': [_json(1, rol: 'Administrador')]}
                : {
                    'totalPaginas': totalPaginas,
                    'datos': cuerpo['pagina'] == 0
                        ? [_json(1, rol: 'Administrador'), _json(2)]
                        : [_json(3, activo: false)],
                  };
          }
          return http.Response(
            jsonEncode({'mensaje': 'ok', 'datos': datos}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    );

    setUp(peticiones.clear);

    test('listar recorre todas las páginas y excluye al usuario autenticado', () async {
      final clientes = await crear().listar();
      expect(clientes.map((c) => c.id), [2, 3]);
      expect(clientes.last.activo, isFalse);
      expect(clientes.first.fechaAlta, isNotNull);
    });

    test('esAdministrador lee el rol del propio cliente', () async {
      expect(await crear().esAdministrador(), isTrue);
    });

    test('cambiarEstado usa la ruta de activar o desactivar', () async {
      final repo = crear();
      await repo.cambiarEstado(rfc: 'RFC2', activo: false);
      await repo.cambiarEstado(rfc: 'RFC2', activo: true);
      expect(peticiones, ['POST /clientes/desactivar', 'POST /clientes/activar']);
    });
  });

  group('ApiClientesRepository: filtros y cuentas', () {
    final peticiones = <String>[];
    final cuerpos = <Map<String, dynamic>>[];

    ApiClientesRepository crear() => ApiClientesRepository(
      ApiClient(
        baseUrl: 'http://api',
        client: MockClient((r) async {
          peticiones.add('${r.method} ${r.url.path}');
          if (r.body.isNotEmpty) cuerpos.add(jsonDecode(r.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({'mensaje': 'ok', 'datos': r.url.path == '/usuarios/me' ? {'clienteId': 1} : {'datos': [], 'totalPaginas': 1}}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    );

    setUp(() {
      peticiones.clear();
      cuerpos.clear();
    });

    test('listar envía al servidor solo los filtros puestos', () async {
      await crear().listar(
        filtros: FiltrosCliente(rfc: 'RFC2', numeroCuenta: '123456789012345678', desde: DateTime(2026, 1, 5)),
      );
      expect(cuerpos.single, {
        'rfc': 'RFC2',
        'numeroCuenta': '123456789012345678',
        'desde': '2026-01-05',
        'pagina': 0,
        'tamanio': 100,
      });
    });

    test('cambiarEstadoCuenta usa PATCH /cuentas/estado', () async {
      await crear().cambiarEstadoCuenta(numeroCuenta: '123456789012345678', activa: false);
      expect(peticiones, ['PATCH /cuentas/estado']);
      expect(cuerpos.single, {'numeroCuenta': '123456789012345678', 'activa': false});
    });

    test('depositar usa POST /cuentas/depositar con el monto entero', () async {
      await crear().depositar(numeroCuenta: '123456789012345678', monto: 2500);
      expect(peticiones, ['POST /cuentas/depositar']);
      expect(cuerpos.single, {'numeroCuenta': '123456789012345678', 'monto': 2500});
    });
  });

  group('FiltrosCliente', () {
    test('sin quita solo el campo indicado', () {
      final f = FiltrosCliente(rfc: 'R', curp: 'C', correo: 'a@b.com', numeroCuenta: '1', desde: DateTime(2026), hasta: DateTime(2026, 2));
      for (final campo in CampoFiltro.values) {
        final menos = f.sin(campo);
        expect(menos.puestos.keys, isNot(contains(campo)));
        expect(menos.cantidad, 5);
      }
      expect(f.puestos.keys.toList(), CampoFiltro.values);
    });

    test('sin nada puesto está vacío', () {
      expect(const FiltrosCliente().vacio, isTrue);
      expect(const FiltrosCliente().toJson(), isEmpty);
    });

    test('cuenta y serializa cada filtro con la fecha en ISO', () {
      final f = FiltrosCliente(
        rfc: 'R',
        curp: 'C',
        correo: 'a@b.com',
        numeroCuenta: '1',
        desde: DateTime(2026, 1, 5),
        hasta: DateTime(2026, 12, 31),
      );
      expect(f.cantidad, 6);
      expect(f.vacio, isFalse);
      expect(f.toJson(), {
        'rfc': 'R',
        'curp': 'C',
        'correo': 'a@b.com',
        'numeroCuenta': '1',
        'desde': '2026-01-05',
        'hasta': '2026-12-31',
      });
    });
  });

  group('ApiClientesRepository con respuestas inválidas', () {
    ApiClientesRepository con(Map<String, Object?> yo, Map<String, Object?> consulta) => ApiClientesRepository(
      ApiClient(
        baseUrl: 'http://api',
        client: MockClient((r) async {
          final datos = r.url.path == '/usuarios/me' ? yo : consulta;
          return http.Response(
            jsonEncode({'mensaje': 'ok', 'datos': datos}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    );

    test('sin identificador del usuario no se puede saber el rol ni listar', () async {
      final repo = con({'clienteId': 'x', 'correo': 1}, {});
      await expectLater(repo.esAdministrador(), throwsA(isA<ConexionException>()));
      await expectLater(repo.listar(), throwsA(isA<ConexionException>()));
    });

    test('una lista que no es lista o un cliente sin id se rechazan', () async {
      await expectLater(
        con({'clienteId': 1}, {'datos': 'nada'}).listar(),
        throwsA(isA<ConexionException>()),
      );
      await expectLater(
        con({'clienteId': 1}, {'datos': [{'id': 'x'}]}).listar(),
        throwsA(isA<ConexionException>()),
      );
    });
  });

  group('ClientesController', () {
    ClientesFalso repo() => ClientesFalso(
      admin: true,
      clientes: [
        clientePrueba(2, 'Zoe', 'Mora'),
        clientePrueba(3, 'Ana', 'Pérez', activo: false),
        clientePrueba(4, 'Luis', 'Soto'),
      ],
    );

    test('detectarRol guarda el rol y queda sin saberse si falla', () async {
      final falso = repo();
      final c = ClientesController(falso);
      expect(c.esAdministrador, isNull);
      await c.detectarRol();
      expect(c.esAdministrador, isTrue);

      falso.errorRol = Exception('sin red');
      await c.detectarRol();
      expect(c.esAdministrador, isNull);
    });

    test('carga, ordena por nombre, busca y filtra por estado', () async {
      final c = ClientesController(repo());
      await c.cargar();
      expect(c.estado, EstadoClientes.listo);
      expect(c.visibles.map((x) => x.perfil.primerNombre), ['Ana', 'Luis', 'Zoe']);
      expect((c.total, c.activos), (3, 2));

      c.buscar('SOTO');
      expect(c.visibles.map((x) => x.id), [4]);
      c.buscar('rfc3');
      expect(c.visibles.map((x) => x.id), [3]);
      c.buscar('');

      c.filtrar(FiltroEstadoCliente.inactivos);
      expect(c.visibles.map((x) => x.id), [3]);
      c.filtrar(FiltroEstadoCliente.activos);
      expect(c.visibles.map((x) => x.id), [4, 2]);
    });

    test('un error de carga se informa y cargar de nuevo lo reintenta', () async {
      final falso = repo()..errorListar = const ConexionException('sin red');
      final c = ClientesController(falso);
      await c.cargar();
      expect(c.estado, EstadoClientes.error);
      expect(c.error, 'sin red');

      falso.errorListar = null;
      await c.cargar();
      expect(c.estado, EstadoClientes.listo);
      final listados = falso.listados;
      await c.cargar(); // ya cargado: no vuelve a pedir
      expect(falso.listados, listados);
    });

    test('cambiarEstado guarda y recarga; con error devuelve el mensaje', () async {
      final falso = repo();
      final c = ClientesController(falso);
      await c.cargar();

      expect(await c.cambiarEstado(c.porId(2)!, activo: false), isNull);
      expect(falso.cambios, [(rfc: 'RFC2', activo: false)]);
      expect(c.porId(2)!.activo, isFalse);
      expect(c.cambiandoId, isNull);

      falso.errorCambiar = const ApiException(409, 'No se pudo');
      expect(await c.cambiarEstado(c.porId(4)!, activo: false), 'No se pudo');
      expect(c.porId(4)!.activo, isTrue);
    });

    test('si falla la recarga tras cambiar, se pide actualizar la lista', () async {
      final falso = repo();
      final c = ClientesController(falso);
      await c.cargar();
      falso.errorListar = Exception('sin red');

      expect(await c.cambiarEstado(c.porId(2)!, activo: false), isNull);
      expect(c.estado, EstadoClientes.error);
    });

    test('aplicarFiltros pide al servidor lo filtrado y los cambios lo conservan', () async {
      final falso = repo();
      final c = ClientesController(falso);
      await c.cargar();
      const filtros = FiltrosCliente(rfc: 'RFC2');

      await c.aplicarFiltros(filtros);
      expect(c.filtrosServidor, same(filtros));
      expect(falso.filtrosPedidos.last, same(filtros));

      await c.cambiarEstado(c.porId(2)!, activo: false);
      expect(falso.filtrosPedidos.last, same(filtros));
    });

    test('cambiarEstadoCuenta guarda y recarga sin tocar al cliente', () async {
      final falso = repo();
      final c = ClientesController(falso);
      await c.cargar();

      expect(await c.cambiarEstadoCuenta('000000000000000002', activa: false), isNull);
      expect(falso.cambiosCuentas, [(numeroCuenta: '000000000000000002', activa: false)]);
      expect(c.porId(2)!.perfil.cuentas.single.activa, isFalse);
      expect(c.porId(2)!.activo, isTrue);
      expect((c.cambiandoId, c.cambiandoCuenta), (null, null));
    });

    test('cambiarEstadoCuenta devuelve el mensaje del servidor o uno por defecto', () async {
      final falso = repo();
      final c = ClientesController(falso);
      await c.cargar();

      falso.errorCuenta = const ApiException(409, 'No puedes activar una cuenta de un cliente inactivo');
      expect(
        await c.cambiarEstadoCuenta('000000000000000003', activa: true),
        'No puedes activar una cuenta de un cliente inactivo',
      );
      falso.errorCuenta = StateError('boom');
      expect(
        await c.cambiarEstadoCuenta('000000000000000003', activa: true),
        'No pudimos cambiar el estado de la cuenta bancaria.',
      );
      expect(falso.cambiosCuentas, isEmpty);
    });

    test('depositar guarda el monto y devuelve el mensaje del servidor o uno por defecto', () async {
      final falso = repo();
      final c = ClientesController(falso);
      await c.cargar();

      expect(await c.depositar('000000000000000002', monto: 100000), isNull);
      expect(falso.depositos, [(numeroCuenta: '000000000000000002', monto: 100000)]);
      expect((c.cambiandoId, c.cambiandoCuenta), (null, null));

      falso.errorCuenta = const ApiException(403, 'Sin permiso');
      expect(await c.depositar('000000000000000002', monto: 10), 'Sin permiso');
      falso.errorCuenta = StateError('boom');
      expect(await c.depositar('000000000000000002', monto: 10), 'No pudimos ingresar el dinero.');
      expect(falso.depositos, hasLength(1));
    });

    test('no se encadenan dos cambios a la vez', () async {
      final falso = repo()..esperaCuenta = Completer<void>();
      final c = ClientesController(falso);
      await c.cargar();

      final primero = c.cambiarEstadoCuenta('000000000000000002', activa: false);
      expect(c.cambiandoCuenta, '000000000000000002');
      expect(await c.cambiarEstadoCuenta('000000000000000004', activa: false), isNull);
      expect(await c.cambiarEstado(c.porId(4)!, activo: false), isNull);
      falso.esperaCuenta!.complete();
      expect(await primero, isNull);
      expect(falso.cambiosCuentas, hasLength(1));
      expect(falso.cambios, isEmpty);
    });

    test('si falla la recarga tras cambiar una cuenta, se pide actualizar la lista', () async {
      final falso = repo();
      final c = ClientesController(falso);
      await c.cargar();
      falso.errorListar = Exception('sin red');

      expect(await c.cambiarEstadoCuenta('000000000000000002', activa: false), isNull);
      expect(c.estado, EstadoClientes.error);
    });

    test('limpiar descarta todo, incluido el rol y los filtros', () async {
      final c = ClientesController(repo());
      await c.detectarRol();
      await c.aplicarFiltros(const FiltrosCliente(rfc: 'RFC2'));
      c.limpiar();
      expect((c.estado, c.total, c.esAdministrador), (EstadoClientes.inicial, 0, null));
      expect(c.filtrosServidor.vacio, isTrue);
    });
  });

  group('ClientesPage', () {
    Future<(ClientesController, ClientesFalso)> abrir(
      WidgetTester tester, {
      int? id,
      bool admin = true,
      List<int>? seleccionados,
    }) async {
      final falso = ClientesFalso(
        admin: admin,
        clientes: [
          clientePrueba(2, 'Zoe', 'Mora'),
          clientePrueba(3, 'Ana', 'Pérez', activo: false),
        ],
      );
      final c = ClientesController(falso);
      await c.detectarRol();
      await montar(
        tester,
        ClientesPage(
          controller: c,
          idSeleccionado: id,
          alSeleccionar: (i) => seleccionados?.add(i),
          alVolver: () {},
        ),
        tamano: const Size(900, 1200),
      );
      await tester.pumpAndSettle();
      return (c, falso);
    }

    testWidgets('muestra una card por cliente con nombre, correo y estado', (tester) async {
      final elegidos = <int>[];
      await abrir(tester, seleccionados: elegidos);

      expect(find.text('Ana Pérez Ruiz'), findsOneWidget);
      expect(find.text('ana@example.com'), findsOneWidget);
      expect(find.text('Zoe Mora Ruiz'), findsOneWidget);
      expect(find.text('Activa'), findsOneWidget);
      expect(find.text('Inactiva'), findsOneWidget);
      expect(find.byIcon(Icons.person), findsNWidgets(2));

      await tester.tap(find.text('Zoe Mora Ruiz'));
      expect(elegidos, [2]);
    });

    testWidgets('busca y filtra por estado', (tester) async {
      await abrir(tester);

      await tester.tap(find.text('Inactivos (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Pérez Ruiz'), findsOneWidget);
      expect(find.text('Zoe Mora Ruiz'), findsNothing);

      await tester.tap(find.text('Todos (2)'));
      await tester.enterText(find.byType(TextField), 'zoe');
      await tester.pumpAndSettle();
      expect(find.text('Zoe Mora Ruiz'), findsOneWidget);
      expect(find.text('Ana Pérez Ruiz'), findsNothing);

      await tester.enterText(find.byType(TextField), 'nadie');
      await tester.pumpAndSettle();
      expect(find.text('Sin resultados'), findsOneWidget);
      await tester.tap(find.text('Quitar filtros'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Pérez Ruiz'), findsOneWidget);
    });

    testWidgets('sin otros clientes lo dice', (tester) async {
      final c = ClientesController(ClientesFalso(admin: true));
      await montar(
        tester,
        ClientesPage(
          controller: c,
          idSeleccionado: null,
          alSeleccionar: (_) {},
          alVolver: () {},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aún no hay otros clientes'), findsOneWidget);
    });

    testWidgets('un error de carga ofrece reintentar', (tester) async {
      final falso = ClientesFalso(admin: true)..errorListar = const ConexionException('sin red');
      final c = ClientesController(falso);
      await montar(
        tester,
        ClientesPage(
          controller: c,
          idSeleccionado: null,
          alSeleccionar: (_) {},
          alVolver: () {},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No pudimos cargar los clientes'), findsOneWidget);

      falso
        ..errorListar = null
        ..clientes = [clientePrueba(2, 'Zoe', 'Mora')];
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Zoe Mora Ruiz'), findsOneWidget);
    });

    testWidgets('quien no es administrador ve un aviso y no se piden clientes', (tester) async {
      final (_, falso) = await abrir(tester, admin: false);
      expect(find.text('Solo para administradores'), findsOneWidget);
      expect(falso.listados, 0);
    });

    testWidgets('el detalle muestra todos los datos del cliente', (tester) async {
      await abrir(tester, id: 3);

      expect(find.text('Ana Pérez Ruiz'), findsWidgets);
      expect(find.text('Datos personales'), findsOneWidget);
      expect(find.text('CURP3'), findsOneWidget);
      expect(find.text('RFC3'), findsOneWidget);
      expect(find.text('Contacto'), findsOneWidget);
      expect(find.text('Empleo'), findsOneWidget);
      expect(find.text('Domicilio'), findsOneWidget);
      expect(find.text('Cuentas bancarias'), findsOneWidget);
      expect(find.text('0000 0000 0000 0000 03'), findsNothing); // está en el otro separador
      expect(find.text('Reactivar cuenta'), findsOneWidget);

      await verCuentas(tester);
      expect(find.text('0000 0000 0000 0000 03'), findsOneWidget);
      expect(find.text('Datos personales'), findsNothing);
      expect(find.text('1 cuenta bancaria'), findsOneWidget);

      // el saldo arranca oculto y el ojito lo muestra
      expect(find.text(r'$ ••••••'), findsOneWidget);
      await tester.tap(find.byTooltip('Mostrar saldo'));
      await tester.pumpAndSettle();
      expect(find.text(r'$ ••••••'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('pestana-info')));
      await tester.pumpAndSettle();
      expect(find.text('Datos personales'), findsOneWidget);
    });

    testWidgets('desactivar pide confirmación y cambia el estado', (tester) async {
      final (c, falso) = await abrir(tester, id: 2);

      await tester.tap(find.text('Desactivar cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('¿Desactivar la cuenta de Zoe?'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(falso.cambios, isEmpty);

      await tester.tap(find.text('Desactivar cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Desactivar'));
      await tester.pumpAndSettle();

      expect(falso.cambios, [(rfc: 'RFC2', activo: false)]);
      expect(c.porId(2)!.activo, isFalse);
      expect(find.text('Reactivar cuenta'), findsOneWidget);
      expect(find.text('Cuenta desactivada'), findsOneWidget);
      await drenarToasts(tester);
    });

    testWidgets('reactivar y los errores del servidor se avisan', (tester) async {
      final (_, falso) = await abrir(tester, id: 3);

      falso.errorCambiar = const ApiException(403, 'Sin permiso');
      await tester.tap(find.text('Reactivar cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reactivar'));
      await tester.pumpAndSettle();
      expect(find.text('Sin permiso'), findsOneWidget);
      expect(falso.cambios, isEmpty);
      await drenarToasts(tester);

      falso.errorCambiar = null;
      await tester.tap(find.text('Reactivar cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reactivar'));
      await tester.pumpAndSettle();
      expect(falso.cambios, [(rfc: 'RFC3', activo: true)]);
      expect(find.text('Desactivar cuenta'), findsOneWidget);
      await drenarToasts(tester);
    });

    testWidgets('desactivar una cuenta bancaria pide confirmación y deja activo al cliente', (tester) async {
      final (c, falso) = await abrir(tester, id: 2);
      await verCuentas(tester);

      await tester.ensureVisible(find.byKey(const ValueKey('cuenta-000000000000000002')));
      await tester.tap(find.byKey(const ValueKey('cuenta-000000000000000002')));
      await tester.pumpAndSettle();
      expect(find.text('¿Desactivar la cuenta bancaria?'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(falso.cambiosCuentas, isEmpty);

      await tester.ensureVisible(find.byKey(const ValueKey('cuenta-000000000000000002')));
      await tester.tap(find.byKey(const ValueKey('cuenta-000000000000000002')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Desactivar'));
      await tester.pumpAndSettle();

      expect(falso.cambiosCuentas, [(numeroCuenta: '000000000000000002', activa: false)]);
      expect(c.porId(2)!.activo, isTrue);
      expect(find.text('Cuenta bancaria desactivada'), findsOneWidget);
      expect(find.text('Activar'), findsOneWidget);
      expect(find.text('Desactivar cuenta'), findsOneWidget); // el cliente sigue activo
      await drenarToasts(tester);
    });

    testWidgets('ingresar dinero solo admite dígitos y hasta 100,000', (tester) async {
      final (_, falso) = await abrir(tester, id: 2);
      await verCuentas(tester);
      final boton = find.byKey(const ValueKey('deposito-000000000000000002'));
      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await tester.pumpAndSettle();

      final campo = find.byKey(const ValueKey('monto-deposito'));
      final confirmar = find.byKey(const ValueKey('confirmar-deposito'));
      String texto() => tester.widget<TextField>(campo).controller!.text;
      bool habilitado() => tester.widget<FilledButton>(confirmar).onPressed != null;

      expect(habilitado(), isFalse);
      await tester.enterText(campo, 'a1 b2.5-3\$');
      await tester.pump();
      expect(texto(), '1253');
      expect(find.text('Solo se permiten números.'), findsOneWidget);
      expect(habilitado(), isTrue);

      await tester.enterText(campo, '100001');
      await tester.pump();
      expect(find.textContaining('No puedes ingresar más de'), findsOneWidget);
      expect(find.text('Máximo por ingreso: \$100,000.00', findRichText: true), findsOneWidget);
      expect(habilitado(), isFalse);

      await tester.enterText(campo, '000');
      await tester.pump();
      expect(find.textContaining('mayor a'), findsOneWidget);
      expect(habilitado(), isFalse);

      await tester.enterText(campo, '100000');
      await tester.pump();
      await tester.tap(confirmar);
      await tester.pumpAndSettle();

      expect(falso.depositos, [(numeroCuenta: '000000000000000002', monto: 100000)]);
      expect(find.text('Dinero ingresado'), findsOneWidget);
      await drenarToasts(tester);
    });

    testWidgets('cancelar el modal de ingresar dinero no abona nada', (tester) async {
      final (_, falso) = await abrir(tester, id: 2);
      await verCuentas(tester);
      final boton = find.byKey(const ValueKey('deposito-000000000000000002'));
      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(falso.depositos, isEmpty);
    });

    testWidgets('activar una cuenta bancaria inactiva y los errores se avisan', (tester) async {
      final falso = ClientesFalso(
        admin: true,
        clientes: [clientePrueba(5, 'Eva', 'Ríos', cuentaActiva: false)],
      );
      final c = ClientesController(falso);
      await c.detectarRol();
      await montar(
        tester,
        ClientesPage(controller: c, idSeleccionado: 5, alSeleccionar: (_) {}, alVolver: () {}),
        tamano: const Size(900, 1200),
      );
      await tester.pumpAndSettle();

      await verCuentas(tester);
      falso.errorCuenta = const ApiException(404, 'Cuenta no encontrada');
      await tester.ensureVisible(find.byKey(const ValueKey('cuenta-000000000000000005')));
      await tester.tap(find.byKey(const ValueKey('cuenta-000000000000000005')));
      await tester.pumpAndSettle();
      expect(find.text('¿Activar la cuenta bancaria?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Activar'));
      await tester.pumpAndSettle();
      expect(find.text('Cuenta no encontrada'), findsOneWidget);
      await drenarToasts(tester);

      falso.errorCuenta = null;
      await tester.ensureVisible(find.byKey(const ValueKey('cuenta-000000000000000005')));
      await tester.tap(find.byKey(const ValueKey('cuenta-000000000000000005')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Activar'));
      await tester.pumpAndSettle();
      expect(falso.cambiosCuentas, [(numeroCuenta: '000000000000000005', activa: true)]);
      expect(find.text('Cuenta bancaria activada'), findsOneWidget);
      await drenarToasts(tester);
    });

    testWidgets('mientras se guarda una cuenta se ve el progreso y no se puede repetir', (tester) async {
      final (_, falso) = await abrir(tester, id: 2);
      falso.esperaCuenta = Completer<void>();
      await verCuentas(tester);

      await tester.ensureVisible(find.byKey(const ValueKey('cuenta-000000000000000002')));
      await tester.tap(find.byKey(const ValueKey('cuenta-000000000000000002')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Desactivar'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      falso.esperaCuenta!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await drenarToasts(tester);
    });

    testWidgets('con el cliente inactivo no se administran sus cuentas bancarias', (tester) async {
      await abrir(tester, id: 3);
      await verCuentas(tester);

      expect(find.text('Reactiva al cliente para administrar sus cuentas bancarias.'), findsOneWidget);
      final boton = tester.widget<OutlinedButton>(find.byKey(const ValueKey('cuenta-000000000000000003')));
      expect(boton.onPressed, isNull);
    });

    testWidgets('un cliente que no existe lo dice y deja volver', (tester) async {
      await abrir(tester, id: 99);
      expect(find.text('No encontramos este cliente'), findsOneWidget);
    });
  });

  group('filtros del servidor', () {
    Future<(ClientesController, ClientesFalso)> abrir(WidgetTester tester) async {
      final falso = ClientesFalso(
        admin: true,
        clientes: [clientePrueba(2, 'Zoe', 'Mora'), clientePrueba(3, 'Ana', 'Pérez')],
      );
      final c = ClientesController(falso);
      await c.detectarRol();
      await montar(
        tester,
        ClientesPage(controller: c, idSeleccionado: null, alSeleccionar: (_) {}, alVolver: () {}),
        tamano: const Size(900, 1200),
      );
      await tester.pumpAndSettle();
      return (c, falso);
    }

    testWidgets('aplica el número de cuenta y se ve cuántos filtros hay', (tester) async {
      final (c, falso) = await abrir(tester);
      expect(find.text('Filtros'), findsOneWidget);

      await tester.tap(find.text('Filtros'));
      await tester.pumpAndSettle();
      expect(find.text('Filtrar clientes'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'Número de cuenta'), '000000000000000002');
      await tester.enterText(find.widgetWithText(TextFormField, 'Correo exacto'), 'ZOE@Example.com');
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();

      expect(c.filtrosServidor.numeroCuenta, '000000000000000002');
      expect(c.filtrosServidor.correo, 'zoe@example.com');
      expect(falso.filtrosPedidos.last.cantidad, 2);
      expect(find.text('Filtros (2)'), findsOneWidget);
      expect(find.text('Filtros aplicados'), findsOneWidget);
      expect(find.text('2 clientes encontrados.'), findsOneWidget);
      await drenarToasts(tester);
    });

    testWidgets('un valor mal escrito no se envía y el diálogo sigue abierto', (tester) async {
      final (_, falso) = await abrir(tester);
      final pedidos = falso.filtrosPedidos.length;

      await tester.tap(find.text('Filtros'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Número de cuenta'), '123');
      await tester.enterText(find.widgetWithText(TextFormField, 'Correo exacto'), 'sin-arroba');
      await tester.enterText(find.widgetWithText(TextFormField, 'RFC'), 'XX');
      await tester.enterText(find.widgetWithText(TextFormField, 'CURP'), 'XX');
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();

      expect(find.text('Son 18 dígitos.'), findsOneWidget);
      expect(find.text('Falta la @ en el correo.'), findsOneWidget);
      expect(find.textContaining('Revisa el RFC'), findsOneWidget);
      expect(find.textContaining('Revisa la CURP'), findsOneWidget);
      expect(find.text('Filtrar clientes'), findsOneWidget);
      expect(falso.filtrosPedidos, hasLength(pedidos));
    });

    testWidgets('RFC y CURP marcan error en vivo y no admiten más caracteres del máximo', (tester) async {
      await abrir(tester);

      await tester.tap(find.text('Filtros'));
      await tester.pumpAndSettle();
      final rfc = find.widgetWithText(TextFormField, 'RFC');
      final curp = find.widgetWithText(TextFormField, 'CURP');
      await tester.enterText(rfc, 'xaxx0101');
      await tester.enterText(curp, 'xeru9001');
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisa el RFC'), findsOneWidget);
      expect(find.textContaining('Revisa la CURP'), findsOneWidget);

      await tester.enterText(rfc, 'XAXX010101ABC99');
      await tester.enterText(curp, 'XERU900101HDFRZN0999');
      await tester.pumpAndSettle();
      expect(tester.widget<TextFormField>(rfc).controller!.text, 'XAXX010101ABC');
      expect(tester.widget<TextFormField>(curp).controller!.text, 'XERU900101HDFRZN09');
      expect(find.textContaining('Revisa'), findsNothing);
    });

    testWidgets('RFC y CURP válidos se envían en mayúsculas', (tester) async {
      final (c, _) = await abrir(tester);

      await tester.tap(find.text('Filtros'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'RFC'), 'xaxx010101abc');
      await tester.enterText(find.widgetWithText(TextFormField, 'CURP'), 'xeru900101hdfrzn09');
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();

      expect(c.filtrosServidor.rfc, 'XAXX010101ABC');
      expect(c.filtrosServidor.curp, 'XERU900101HDFRZN09');
      await drenarToasts(tester);
    });

    testWidgets('elige y quita las fechas de alta', (tester) async {
      final (c, _) = await abrir(tester);

      await tester.tap(find.text('Filtros'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, 'Alta desde'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, 'Alta hasta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar Alta hasta'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, 'Alta desde'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar Alta desde'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(InkWell, 'Alta desde'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();

      expect(c.filtrosServidor.desde, isNotNull);
      expect(c.filtrosServidor.hasta, isNull);
      await drenarToasts(tester);
    });

    testWidgets('un rango de fechas al revés no se aplica', (tester) async {
      final (c, falso) = await abrir(tester);
      await c.aplicarFiltros(FiltrosCliente(desde: DateTime(2026, 1, 10), hasta: DateTime(2026, 1, 5)));
      await tester.pumpAndSettle();
      final pedidos = falso.filtrosPedidos.length;

      await tester.tap(find.text('Filtros (2)'));
      await tester.pumpAndSettle();
      expect(find.text('"Desde" no puede ser posterior a "Hasta".'), findsOneWidget);
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();

      expect(find.text('Filtrar clientes'), findsOneWidget);
      expect(falso.filtrosPedidos, hasLength(pedidos));
    });

    testWidgets('Limpiar quita los filtros y Cancelar no cambia nada', (tester) async {
      final (c, falso) = await abrir(tester);
      await c.aplicarFiltros(const FiltrosCliente(rfc: 'XAXX010101ABC'));
      await tester.pumpAndSettle();
      final pedidos = falso.filtrosPedidos.length;

      await tester.tap(find.text('Filtros (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(falso.filtrosPedidos, hasLength(pedidos));

      await tester.tap(find.text('Filtros (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limpiar'));
      await tester.pumpAndSettle();
      expect(c.filtrosServidor.vacio, isTrue);
      expect(find.text('Filtros'), findsOneWidget);
    });

    testWidgets('sin coincidencias en el servidor no dice que faltan clientes y deja quitar los filtros', (tester) async {
      final (c, falso) = await abrir(tester);
      falso.clientes = [];
      await c.aplicarFiltros(const FiltrosCliente(rfc: 'XAXX010101ABC'));
      await tester.pumpAndSettle();

      expect(find.text('Sin resultados'), findsOneWidget);
      expect(find.text('Aún no hay otros clientes'), findsNothing);

      falso.clientes = [clientePrueba(2, 'Zoe', 'Mora')];
      await tester.tap(find.text('Quitar filtros'));
      await tester.pumpAndSettle();
      expect(c.filtrosServidor.vacio, isTrue);
      expect(find.text('Zoe Mora Ruiz'), findsOneWidget);
    });
  });

  group('franja de filtros activos', () {
    testWidgets('muestra un chip por filtro, se quitan de uno en uno o todos a la vez', (tester) async {
      final falso = ClientesFalso(
        admin: true,
        clientes: [clientePrueba(2, 'Zoe', 'Mora'), clientePrueba(3, 'Ana', 'Pérez')],
      );
      final c = ClientesController(falso);
      await c.detectarRol();
      await montar(
        tester,
        ClientesPage(controller: c, idSeleccionado: null, alSeleccionar: (_) {}, alVolver: () {}),
        tamano: const Size(900, 1200),
      );
      await tester.pumpAndSettle();
      expect(find.text('Quitar todos'), findsNothing);

      await c.aplicarFiltros(
        FiltrosCliente(
          numeroCuenta: '000000000000000002',
          correo: 'zoe@example.com',
          rfc: 'XAXX010101ABC',
          curp: 'XERU900101HDFRZN09',
          desde: DateTime(2026, 1, 5),
          hasta: DateTime(2026, 2, 5),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 clientes'), findsOneWidget);
      expect(find.text('Cuenta ••••\u00a00002'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'zoe@example.com'), findsOneWidget);
      expect(find.text('RFC XAXX010101ABC'), findsOneWidget);
      expect(find.text('CURP XERU900101HDFRZN09'), findsOneWidget);
      expect(find.textContaining('Desde'), findsOneWidget);
      expect(find.textContaining('Hasta'), findsOneWidget);
      expect(find.text('Filtros (6)'), findsOneWidget);

      await tester.tap(find.byTooltip('Quitar filtro').first);
      await tester.pumpAndSettle();
      expect(c.filtrosServidor.numeroCuenta, isNull);
      expect(c.filtrosServidor.cantidad, 5);

      await tester.tap(find.text('Quitar todos'));
      await tester.pumpAndSettle();
      expect(c.filtrosServidor.vacio, isTrue);
      expect(find.text('Quitar todos'), findsNothing);
      expect(find.text('Filtros'), findsOneWidget);
    });

    testWidgets('con un solo cliente lo dice en singular', (tester) async {
      final falso = ClientesFalso(admin: true, clientes: [clientePrueba(2, 'Zoe', 'Mora')]);
      final c = ClientesController(falso);
      await montar(
        tester,
        ClientesPage(controller: c, idSeleccionado: null, alSeleccionar: (_) {}, alVolver: () {}),
        tamano: const Size(900, 1200),
      );
      await c.aplicarFiltros(const FiltrosCliente(rfc: 'XAXX010101ABC'));
      await tester.pumpAndSettle();
      expect(find.text('1 cliente'), findsOneWidget);
    });
  });

  group('en móvil', () {
    // Teléfono pequeño. La fuente de las pruebas (Ahem) es casi el doble de ancha que la real,
    // así que lo que cabe aquí cabe con holgura en un dispositivo, incluso con letra grande.
    Future<(ClientesController, ClientesFalso)> abrir(WidgetTester tester, {int? id}) async {
      final falso = ClientesFalso(
        admin: true,
        clientes: [
          clientePrueba(2, 'Zoe', 'Mora'),
          clientePrueba(3, 'Ana', 'Pérez', activo: false),
          clientePrueba(5, 'Eva', 'Ríos', cuentaActiva: false),
        ],
      );
      final c = ClientesController(falso);
      await c.detectarRol();
      await montar(
        tester,
        ClientesPage(controller: c, idSeleccionado: id, alSeleccionar: (_) {}, alVolver: () {}),
        tamano: const Size(360, 740),
      );
      await tester.pumpAndSettle();
      return (c, falso);
    }

    testWidgets('la lista usa un botón de filtros compacto y la franja no se desborda', (tester) async {
      final (c, _) = await abrir(tester);
      expect(find.text('Filtros'), findsNothing);
      expect(find.byTooltip('Filtros'), findsOneWidget);

      await c.aplicarFiltros(
        FiltrosCliente(
          numeroCuenta: '000000000000000002',
          correo: 'una-direccion-de-correo-muy-larga-para-probar@dominio-largo.example.com',
          rfc: 'XAXX010101ABC',
          curp: 'XERU900101HDFRZN09',
          desde: DateTime(2026, 1, 5),
          hasta: DateTime(2026, 2, 5),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('6'), findsOneWidget); // insignia con la cantidad
      expect(find.text('Quitar todos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el diálogo de filtros cabe, apila las fechas y muestra los errores', (tester) async {
      await abrir(tester);

      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      expect(find.text('Filtrar clientes'), findsOneWidget);
      final desde = tester.getTopLeft(find.widgetWithText(InkWell, 'Alta desde'));
      final hasta = tester.getTopLeft(find.widgetWithText(InkWell, 'Alta hasta'));
      expect(hasta.dy, greaterThan(desde.dy));
      expect(hasta.dx, desde.dx);

      await tester.enterText(find.widgetWithText(TextFormField, 'Número de cuenta'), '1');
      await tester.enterText(find.widgetWithText(TextFormField, 'Correo exacto'), 'x');
      await tester.ensureVisible(find.text('Aplicar'));
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();
      expect(find.text('Son 18 dígitos.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('las cuentas bancarias y su confirmación caben en la pantalla', (tester) async {
      final (_, falso) = await abrir(tester, id: 2);
      await verCuentas(tester);

      await tester.ensureVisible(find.byKey(const ValueKey('cuenta-000000000000000002')));
      await tester.tap(find.byKey(const ValueKey('cuenta-000000000000000002')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.credit_card_off_outlined), findsWidgets);
      expect(find.text('¿Desactivar la cuenta bancaria?'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.widgetWithText(FilledButton, 'Desactivar'));
      await tester.pumpAndSettle();
      expect(falso.cambiosCuentas, hasLength(1));
      expect(tester.takeException(), isNull);
      await drenarToasts(tester);
    });

    testWidgets('con el cliente inactivo el aviso y las cuentas caben', (tester) async {
      await abrir(tester, id: 3);
      await verCuentas(tester);
      await tester.ensureVisible(find.text('Reactiva al cliente para administrar sus cuentas bancarias.'));
      await tester.pumpAndSettle();
      expect(find.text('Reactiva al cliente para administrar sus cuentas bancarias.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('menú', () {
    Future<Dependencias> crear({required bool admin}) async {
      final pagos = PagosFalso()..alHistorial = (_) async => pagina([]);
      final deps = Dependencias.crear(
        autenticacion: GatewayFalso(),
        almacenSesion: AlmacenFalso()..guardada = sesionPrueba(),
        catalogoRepositorio: CatalogoFalso(() async => []),
        pagosRepositorio: pagos,
        cuentasRepositorio: CuentasFalso(() async => <Cuenta>[]),
        perfilRepositorio: PerfilFalso(),
        clientesRepositorio: ClientesFalso(
          admin: admin,
          clientes: [clientePrueba(2, 'Zoe', 'Mora')],
        ),
      );
      await deps.sesion.restaurar();
      return deps;
    }

    Future<void> abrir(
      WidgetTester tester,
      Dependencias deps,
      ConstructorShell shell,
      Size tamano,
    ) async {
      tester.view.physicalSize = tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GestoPagoApp(dependencias: deps, shell: shell));
      await tester.pumpAndSettle();
    }

    for (final (nombre, shell, tamano) in [
      ('barra lateral web', construirShellWeb, const Size(1300, 900)),
      ('barra inferior web', construirShellWeb, const Size(500, 900)),
      ('barra inferior móvil', construirShellMovil, const Size(500, 900)),
    ]) {
      testWidgets('el administrador ve Clientes en la $nombre', (tester) async {
        final deps = await crear(admin: true);
        await abrir(tester, deps, shell, tamano);

        await tester.tap(find.text('Clientes').first);
        await tester.pumpAndSettle();
        expect(find.text('Zoe Mora Ruiz'), findsOneWidget);

        await tester.tap(find.text('Zoe Mora Ruiz'));
        await tester.pumpAndSettle();
        expect(find.text('Desactivar cuenta'), findsOneWidget);
        expect(find.text('Cliente'), findsWidgets); // título de la pantalla de detalle

        await tester.pumpWidget(const SizedBox());
        deps.sesion.dispose();
      });

      testWidgets('quien no es administrador no ve Clientes en la $nombre', (tester) async {
        final deps = await crear(admin: false);
        await abrir(tester, deps, shell, tamano);
        expect(find.text('Clientes'), findsNothing);
        expect(find.text('Mi perfil'), findsWidgets); // el menú sigue con sus cuatro secciones

        await tester.pumpWidget(const SizedBox());
        deps.sesion.dispose();
      });
    }

    testWidgets('quien no es administrador no entra por la ruta directa', (tester) async {
      final deps = await crear(admin: false);
      await abrir(tester, deps, construirShellWeb, const Size(1300, 900));

      GoRouterHelper.ir(tester, '/clientes');
      await tester.pumpAndSettle();
      expect(find.text('Zoe Mora Ruiz'), findsNothing);
      expect(find.text('Buscar por servicio o producto'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      deps.sesion.dispose();
    });
  });
}

/// Navega con el router de la app montada.
class GoRouterHelper {
  static void ir(WidgetTester tester, String ruta) =>
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go(ruta);
}
