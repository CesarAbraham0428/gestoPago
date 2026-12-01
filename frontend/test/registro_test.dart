import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/authentication/application/sesion_controller.dart';
import 'package:frontend/authentication/domain/ports/registro_gateway.dart';
import 'package:frontend/authentication/domain/validadores_registro.dart';
import 'package:frontend/authentication/infraestructure/adapters/api_registro_gateway.dart';
import 'package:frontend/authentication/infraestructure/ui/login_page.dart';
import 'package:frontend/authentication/infraestructure/ui/registro_page.dart';
import 'package:frontend/core/catalogos/codigo_postal.dart';
import 'package:frontend/core/error/app_exception.dart';
import 'package:frontend/core/error/mensajes_usuario.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/validation/texto_seguro.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers/falsos.dart';

class _RegistroFalso implements RegistroGateway {
  Object? error;
  final List<Map<String, Object?>> enviados = [];
  final List<String> tokensUsados = [];

  /// Correos a los que se mandó código y pares (correo, código) que se canjearon.
  final List<String> codigosEnviados = [];
  final List<(String, String)> verificados = [];
  Object? errorAlEnviarCodigo;
  Object? errorAlVerificar;

  /// Nombres de la API que el servidor dirá que ya existen.
  List<String> repetidosEnServidor = [];
  final List<Map<String, String>> consultas = [];
  Object? errorAlComprobar;

  @override
  Future<List<String>> repetidos(Map<String, String> datos) async {
    // ignore: only_throw_errors
    if (errorAlComprobar != null) throw errorAlComprobar!;
    consultas.add(datos);
    return repetidosEnServidor.where(datos.containsKey).toList();
  }

  @override
  Future<void> enviarCodigoCorreo(String correo) async {
    // ignore: only_throw_errors
    if (errorAlEnviarCodigo != null) throw errorAlEnviarCodigo!;
    codigosEnviados.add(correo);
  }

  @override
  Future<String> verificarCodigoCorreo(String correo, String codigo) async {
    // ignore: only_throw_errors
    if (errorAlVerificar != null) throw errorAlVerificar!;
    verificados.add((correo, codigo));
    return 'token-$codigo';
  }

  @override
  Future<void> registrar(Map<String, Object?> datos, String tokenCorreo) async {
    // ignore: only_throw_errors
    if (error != null) throw error!;
    tokensUsados.add(tokenCorreo);
    enviados.add(datos);
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  group('ValidadoresRegistro', () {
    test('nombres y apellidos: mínimo 2 letras', () {
      expect(ValidadoresRegistro.nombre('A'), isNotNull);
      expect(ValidadoresRegistro.nombre('Al'), isNull);
      expect(ValidadoresRegistro.nombre('J', opcional: true), isNotNull);
      expect(ValidadoresRegistro.nombre('', opcional: true), isNull);
    });

    test('requerido con mínimo y máximo (calle y colonia: 3 a 100)', () {
      expect(ValidadoresRegistro.requerido('Ab', min: 3, max: 100), isNotNull);
      expect(ValidadoresRegistro.requerido('Abc', min: 3, max: 100), isNull);
      expect(
        ValidadoresRegistro.requerido('x' * 100, min: 3, max: 100),
        isNull,
      );
      expect(
        ValidadoresRegistro.requerido('x' * 101, min: 3, max: 100),
        isNotNull,
      );
    });

    test('el formato de texto deja un espacio entre palabras y avisa por qué descarta', () {
      String? aviso;
      String dar(String t, {bool espacios = true}) =>
          TextoSeguro.formato(espacios: espacios, alRechazar: (a) => aviso = a)
              .formatEditUpdate(
                TextEditingValue.empty,
                TextEditingValue(text: t),
              )
              .text;

      expect(dar('Av  de los  Héroes'), 'Av de los Héroes');
      expect(aviso, TextoSeguro.avisoEspacioDoble);
      expect(dar(' Av'), 'Av');
      expect(aviso, TextoSeguro.avisoEspacioInicial);
      expect(dar('Av '), 'Av '); // el espacio final se tolera al teclear
      expect(aviso, isNull);
      expect(dar("a-b;c'"), 'abc');
      expect(aviso, TextoSeguro.avisoSimbolos);
      expect(dar('a b', espacios: false), 'ab');
      expect(aviso, TextoSeguro.avisoSinEspacios);

      // Donde no van números (calle, colonia, municipio, estado, nombres).
      String letras(String t) =>
          TextoSeguro.formato(
                espacios: true,
                numeros: false,
                alRechazar: (a) => aviso = a,
              )
              .formatEditUpdate(
                TextEditingValue.empty,
                TextEditingValue(text: t),
              )
              .text;
      expect(letras('Calle 5 de Mayo'), 'Calle  de Mayo'.replaceAll('  ', ' '));
      expect(aviso, TextoSeguro.avisoSinNumeros);
      expect(letras('Héroes'), 'Héroes');
      expect(aviso, isNull);
      expect(ValidadoresRegistro.textoDomicilio('Calle 5'), isNotNull);
      expect(
        ValidadoresRegistro.textoDomicilio('Avenida de los Héroes'),
        isNull,
      );
      expect(ValidadoresRegistro.empresa('Acme 2'), isNull); // la empresa admite cifras
      expect(ValidadoresRegistro.empresa('Acme-2'), isNotNull);
      expect(ValidadoresRegistro.empresa('Acme SA'), isNull);

      // Donde no van letras: teléfonos y código postal.
      String monto(String t) => TextoSeguro.monto(alRechazar: (a) => aviso = a)
          .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: t))
          .text;
      expect(monto('12a3.4.567'), '123.45');
      expect(aviso, TextoSeguro.avisoMonto);
      expect(monto('1500.50'), '1500.50');
      expect(aviso, isNull);
    });

    test(
      'texto libre y correo rechazan espacios y símbolos de inyección SQL',
      () {
        for (final malo in [
          "x'--",
          'a;b',
          ' a',
          'a  b',
          'a"b',
          '1=1',
          'a(b)',
          'a/*b',
        ]) {
          expect(ValidadoresRegistro.requerido(malo), isNotNull, reason: malo);
          expect(TextoSeguro.validar(malo), isNotNull, reason: malo);
        }
        expect(ValidadoresRegistro.requerido('Reforma10'), isNull);
        expect(TextoSeguro.validar(''), isNull);
        // Un espacio entre palabras sí; al final se tolera (se recorta al enviar).
        expect(ValidadoresRegistro.requerido('Avenida de los Héroes'), isNull);
        expect(TextoSeguro.validar('Avenida '), isNull);
        expect(ValidadoresRegistro.correo("a'or'1'='1@x.com"), isNotNull);
        expect(ValidadoresRegistro.correo('a;b@x.com'), isNotNull);
        expect(
          ValidadoresRegistro.correo('ana_perez-1@mail.example.com'),
          isNull,
        );
      },
    );

    test('nombre: letras, 2 a 50, opcional vacío', () {
      expect(ValidadoresRegistro.nombre('MaríaJosé'), isNull);
      expect(
        ValidadoresRegistro.nombre('María José'),
        isNotNull,
      ); // sin espacios
      expect(ValidadoresRegistro.nombre(''), isNotNull);
      expect(ValidadoresRegistro.nombre('', opcional: true), isNull);
      expect(ValidadoresRegistro.nombre('A'), isNotNull);
      expect(ValidadoresRegistro.nombre('Ana2'), isNotNull);
    });

    test('CURP y RFC con el formato de la API (acepta minúsculas)', () {
      expect(ValidadoresRegistro.curp('HEGG560427MVZRRL04'), isNull);
      expect(ValidadoresRegistro.curp('hegg560427mvzrrl04'), isNull);
      expect(ValidadoresRegistro.curp('HEGG560427'), isNotNull);
      expect(ValidadoresRegistro.rfc('VECJ880326XXX'), isNull);
      expect(ValidadoresRegistro.rfc('VECJ88'), isNotNull);
      expect(ValidadoresRegistro.curp(''), isNotNull);
      expect(ValidadoresRegistro.rfc(''), isNotNull);
    });

    test('teléfono y código postal', () {
      expect(ValidadoresRegistro.telefono('5512345678'), isNull);
      expect(ValidadoresRegistro.telefono('551234'), isNotNull);
      // Números inventados: repetidos, alternados, consecutivos o que empiezan con 0 o 1.
      for (final absurdo in [
        '5555555555',
        '5151515151',
        '5500000000',
        '2345678901',
        '9876543210',
      ]) {
        expect(
          ValidadoresRegistro.telefono(absurdo),
          contains('no parece real'),
          reason: absurdo,
        );
      }
      for (final inicio in ['0123456789', '1512345678']) {
        expect(
          ValidadoresRegistro.telefono(inicio),
          contains('0 ni con 1'),
          reason: inicio,
        );
      }
      expect(ValidadoresRegistro.telefono('5598765432'), isNull);
      expect(ValidadoresRegistro.telefono('', opcional: true), isNull);
      expect(ValidadoresRegistro.telefono(''), isNotNull);
      expect(ValidadoresRegistro.telefonoAlternativo('', '5512345678'), isNull);
      expect(
        ValidadoresRegistro.telefonoAlternativo('5598765432', '5512345678'),
        isNull,
      );
      expect(
        ValidadoresRegistro.telefonoAlternativo('5512345678', '5512345678'),
        isNotNull,
      );
      expect(
        ValidadoresRegistro.telefonoAlternativo('551', '5512345678'),
        isNotNull,
      );
      expect(ValidadoresRegistro.codigoPostal('06600'), isNull);
      expect(ValidadoresRegistro.codigoPostal('066'), isNotNull);
      expect(ValidadoresRegistro.requerido('  '), isNotNull);
      expect(ValidadoresRegistro.requerido('x' * 11, max: 10), isNotNull);
    });

    test('longitudes máximas como en el servidor', () {
      expect(ValidadoresRegistro.nombre('a' * 50), isNull);
      expect(ValidadoresRegistro.nombre('a' * 51), isNotNull);
      expect(ValidadoresRegistro.requerido('x' * 250), isNull);
      expect(ValidadoresRegistro.requerido('x' * 251), isNotNull);
      expect(ValidadoresRegistro.requerido('x' * 1000, max: 1000), isNull);
      expect(ValidadoresRegistro.requerido('x' * 1001, max: 1000), isNotNull);
    });

    test('correo con la regla de la base de datos', () {
      expect(ValidadoresRegistro.correo('ana@example.com'), isNull);
      expect(ValidadoresRegistro.correo('ana.perez@mail.example.com'), isNull);
      for (final malo in [
        'ana@example',
        'a@b..com',
        'a@.com',
        'a b@x.com',
        '@x.com',
        'a@x.com.',
      ]) {
        expect(ValidadoresRegistro.correo(malo), isNotNull, reason: malo);
      }
      expect(ValidadoresRegistro.correo('${'a' * 90}@example.com'), isNotNull);
      expect(ValidadoresRegistro.correo(''), isNotNull);
    });

    test('el registro solo acepta dominios comunes', () {
      for (final bien in ['a@gmail.com', 'a@Outlook.com', 'a@hotmail.com']) {
        expect(ValidadoresRegistro.correo(bien, soloComunes: true), isNull);
      }
      for (final mal in ['q@g.com', 'ana@example.com', 'ana@empresa.mx']) {
        expect(
          ValidadoresRegistro.correo(mal, soloComunes: true),
          'Usa un correo de Gmail, Outlook, Hotmail, Yahoo o iCloud.',
          reason: mal,
        );
      }
    });

    test('cada error del correo dice qué corregir', () {
      const esperados = {
        'ana.example.com': 'Falta la @ en el correo.',
        'a@b@x.com': 'El correo solo puede tener una @.',
        'a b@x.com': 'El correo no puede tener espacios.',
        '@x.com': 'Falta el nombre antes de la @.',
        'ana@': 'Falta el dominio después de la @.',
        'ana@gmail': 'Al dominio le falta la terminación, como .com o .mx.',
        'ana@.com': 'El dominio tiene un punto mal colocado.',
        'ana@gmail..com': 'El dominio tiene un punto mal colocado.',
        'ana@gmail.com.': 'El dominio tiene un punto mal colocado.',
        'ana@gmail.c': 'La terminación del dominio es demasiado corta.',
        'ana@gma_il.com':
            'Usa solo letras, números, punto, guion y guion bajo.',
      };
      esperados.forEach((correo, mensaje) {
        expect(ValidadoresRegistro.correo(correo), mensaje, reason: correo);
      });
    });

    test('mayoría de edad: exactamente 18 años cumplidos', () {
      final hoy = DateTime(2026, 11, 20);
      expect(
        ValidadoresRegistro.fechaMaximaNacimiento(hoy),
        DateTime(2008, 11, 20),
      );
      expect(
        ValidadoresRegistro.fechaNacimiento(DateTime(2008, 11, 20), hoy: hoy),
        isNull,
      );
      expect(
        ValidadoresRegistro.fechaNacimiento(DateTime(2008, 11, 21), hoy: hoy),
        isNotNull,
      );
      expect(
        ValidadoresRegistro.fechaNacimiento(DateTime(1980, 1, 1), hoy: hoy),
        isNull,
      );
      expect(ValidadoresRegistro.fechaNacimiento(null, hoy: hoy), isNotNull);
      // 29 de febrero: hace 18 años cae en el 28 si ese año no fue bisiesto.
      expect(
        ValidadoresRegistro.fechaMaximaNacimiento(DateTime(2028, 2, 29)),
        DateTime(2010, 2, 28),
      );
      expect(
        ValidadoresRegistro.fechaMaximaNacimiento(DateTime(2026, 2, 28)),
        DateTime(2008, 2, 28),
      );
    });

    test('contraseña: pide los cinco requisitos y la confirmación', () {
      expect(ValidadoresRegistro.password('Segura123!'), isNull);
      expect(ValidadoresRegistro.password('Segura12345!'), isNull); // 12
      expect(ValidadoresRegistro.password('Segura123456!'), isNotNull); // 13
      for (final mala in [
        'segura123!',
        'SEGURA123!',
        'Segurísima!',
        'Segura1234',
        'Ab1!',
        'Aa1!${'x' * 80}',
      ]) {
        expect(ValidadoresRegistro.password(mala), isNotNull, reason: mala);
      }
      expect(ValidadoresRegistro.password(''), isNotNull);
      expect(
        ValidadoresRegistro.confirmacion('Segura123!', 'Segura123!'),
        isNull,
      );
      expect(ValidadoresRegistro.confirmacion('otra', 'Segura123!'), isNotNull);
      expect(ValidadoresRegistro.confirmacion('', 'Segura123!'), isNotNull);
    });
  });

  group('ApiRegistroGateway', () {
    ApiClient api(
      int estado, {
      void Function(http.Request)? alVer,
      Object? datos,
      String mensaje =
          'Verifique la información capturada e intente nuevamente.',
    }) => ApiClient(
      baseUrl: 'http://api',
      tokenReader: () => 'jwt',
      client: MockClient((r) async {
        alVer?.call(r);
        return http.Response(
          jsonEncode({'mensaje': mensaje, 'datos': datos}),
          estado,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    test('envía POST /clientes sin token', () async {
      http.Request? vista;
      await ApiRegistroGateway(api(201, alVer: (r) => vista = r))
          .registrar({'primerNombre': 'Ana'}, 'tok');
      expect(vista!.method, 'POST');
      expect(vista!.url.path, '/clientes');
      expect(vista!.headers.containsKey('Authorization'), isFalse);
      expect(vista!.headers['X-Verificacion-Correo'], 'tok');
      expect(jsonDecode(vista!.body), {'primerNombre': 'Ana'});
    });

    test(
      'enviarCodigoCorreo y verificarCodigoCorreo usan las rutas públicas',
      () async {
        http.Request? vista;
        await ApiRegistroGateway(api(200, alVer: (r) => vista = r))
            .enviarCodigoCorreo('ana@gmail.com');
        expect(vista!.url.path, '/clientes/correo/codigo');
        expect(vista!.headers.containsKey('Authorization'), isFalse);
        expect(jsonDecode(vista!.body), {'correoElectronico': 'ana@gmail.com'});

        final token = await ApiRegistroGateway(
          api(200, alVer: (r) => vista = r, datos: {'token': 'abc'}),
        ).verificarCodigoCorreo('ana@gmail.com', '123456');
        expect(token, 'abc');
        expect(vista!.url.path, '/clientes/correo/verificar');
        expect(jsonDecode(vista!.body), {
          'correoElectronico': 'ana@gmail.com',
          'codigo': '123456',
        });
      },
    );

    test(
      'verificarCodigoCorreo sin token en la respuesta falla y 401 se propaga',
      () async {
        await expectLater(
          ApiRegistroGateway(api(200))
              .verificarCodigoCorreo('a@b.mx', '123456'),
          throwsA(isA<ConexionException>()),
        );
        await expectLater(
          ApiRegistroGateway(
            api(401, mensaje: 'Código de verificación incorrecto'),
          ).verificarCodigoCorreo('a@b.mx', '123456'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'mensaje',
              'Código de verificación incorrecto.',
            ),
          ),
        );
      },
    );

    test('409 conserva el mensaje del servidor que nombra los datos', () async {
      await expectLater(
        ApiRegistroGateway(
          api(409, mensaje: 'Ya están registrados: CURP y RFC'),
        ).registrar({}, 'tok'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'mensaje',
            'Ya están registrados: CURP y RFC.',
          ),
        ),
      );
    });

    test('repetidos consulta /clientes/disponibilidad sin token', () async {
      http.Request? vista;
      final r = await ApiRegistroGateway(
        api(
          200,
          alVer: (q) => vista = q,
          datos: {
            'duplicados': ['rfc', 'telefonoMovil'],
          },
        ),
      ).repetidos({'rfc': 'VECJ880326XXX', 'telefonoMovil': '5512345678'});
      expect(r, ['rfc', 'telefonoMovil']);
      expect(vista!.method, 'POST');
      expect(vista!.url.path, '/clientes/disponibilidad');
      expect(vista!.headers.containsKey('Authorization'), isFalse);
      expect(jsonDecode(vista!.body), {
        'rfc': 'VECJ880326XXX',
        'telefonoMovil': '5512345678',
      });
    });

    test('repetidos sin la lista devuelve vacío', () async {
      expect(
        await ApiRegistroGateway(api(200)).repetidos({'curp': 'X'}),
        isEmpty,
      );
    });

    test('otros errores se propagan', () async {
      await expectLater(
        ApiRegistroGateway(api(400)).registrar({}, 'tok'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'estado', 400)),
      );
    });
  });

  group('RegistroPage', () {
    late _RegistroFalso registro;
    late int volvio;

    setUp(() {
      registro = _RegistroFalso();
      volvio = 0;
    });

    Future<void> abrir(
      WidgetTester tester, {
      Size tamano = const Size(900, 1800),
      CodigoPostalRepository codigos = const SinCodigosPostales(),
    }) async {
      tester.view.physicalSize = tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RegistroPage(
            registro: registro,
            catalogos: CatalogosFalso(),
            codigosPostales: codigos,
            alVolver: () => volvio++,
          ),
        ),
      );
    }

    Finder campo(String nombre) => find.byKey(ValueKey('reg-$nombre'));
    Future<void> escribir(WidgetTester t, String nombre, String texto) =>
        t.enterText(campo(nombre), texto);
    Future<void> boton(WidgetTester t, String texto) async {
      // Con el domicilio apilado el botón puede quedar bajo el pliegue.
      await t.ensureVisible(find.widgetWithText(FilledButton, texto));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, texto));
      await t.pumpAndSettle();
    }

    Future<void> elegir(
      WidgetTester t,
      String desplegable,
      String opcion,
    ) async {
      await t.ensureVisible(campo(desplegable));
      await t.tap(campo(desplegable));
      await t.pumpAndSettle();
      await t.tap(find.text(opcion).last);
      await t.pumpAndSettle();
    }

    Future<void> pasoNombre(WidgetTester t) async {
      await escribir(t, 'primerNombre', 'Ana');
      await escribir(t, 'apellidoPaterno', 'Pérez');
      await escribir(t, 'apellidoMaterno', 'López');
      await t.tap(campo('fecha'));
      await t.pumpAndSettle();
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      await elegir(t, 'Sexo', 'Femenino');
      await boton(t, 'Continuar');
    }

    Future<void> pasoIdentidad(WidgetTester t) async {
      await elegir(t, 'Estado civil', 'Union libre');
      await elegir(t, 'nacionalidad', 'Mexicana');
      await escribir(t, 'curp', 'hegg560427mvzrrl04');
      await escribir(t, 'rfc', 'VECJ880326XXX');
      await escribir(t, 'telefonoMovil', '5512345678');
      await boton(t, 'Continuar');
    }

    Future<void> paso1(WidgetTester t) async {
      await pasoNombre(t);
      await pasoIdentidad(t);
    }

    /// Del paso de empresa solo se llena lo obligatorio: el nombre de la empresa.
    Future<void> soloEmpresa(WidgetTester t) async {
      await escribir(t, 'empresa', 'Acme SA');
      await boton(t, 'Continuar');
    }

    Future<void> paso2(WidgetTester t) async {
      await escribir(t, 'empresa', 'Acme SA');
      await elegir(t, 'ocupacion', 'Contabilidad');
      await elegir(t, 'Ingreso mensual', r'$10,000 a $19,999');
      await boton(t, 'Continuar');
    }

    Future<void> paso3(WidgetTester t) async {
      await escribir(t, 'calle', 'Reforma');
      await escribir(t, 'numeroExterior', '10');
      await escribir(t, 'colonia', 'Centro');
      await escribir(t, 'municipio', 'Cuauhtémoc');
      await escribir(t, 'estado', 'CDMX');
      await escribir(t, 'codigoPostal', '06600');
      await elegir(t, 'pais', 'México');
      await boton(t, 'Continuar');
    }

    /// Último paso en dos tiempos: pide el código al correo y lo canjea para crear la cuenta.
    Future<void> crearCuenta(WidgetTester t, {String codigo = '123456'}) async {
      await boton(t, 'Crear mi cuenta');
      await escribir(t, 'codigo', codigo);
      await boton(t, 'Verificar y crear cuenta');
    }

    Future<void> paso4(WidgetTester t) async {
      await escribir(t, 'correo', 'ana@gmail.com');
      await escribir(t, 'password', 'Segura123!');
      await escribir(t, 'confirmacion', 'Segura123!');
    }

    testWidgets('no avanza con campos vacíos y muestra los errores', (
      tester,
    ) async {
      await abrir(tester);
      await boton(tester, 'Continuar');
      expect(find.text('Paso 1 de 5'), findsOneWidget);
      expect(find.text('Este campo es obligatorio.'), findsWidgets);
      expect(
        find.text('Selecciona tu fecha de nacimiento (18 años o más).'),
        findsOneWidget,
      );
    });

    testWidgets('recorre los cinco pasos y registra con los datos correctos', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text('Tu nombre'), findsOneWidget);
      await paso1(tester);
      expect(find.text('Paso 3 de 5'), findsOneWidget);
      await paso2(tester);
      expect(find.text('Paso 4 de 5'), findsOneWidget);
      await paso3(tester);
      expect(find.text('Acceso a tu cuenta'), findsOneWidget);
      expect(find.textContaining(r'saldo de $0.00'), findsOneWidget);
      await paso4(tester);
      await crearCuenta(tester);

      expect(find.text('¡Tu cuenta está lista!'), findsOneWidget);
      final d = registro.enviados.single;
      expect(d['primerNombre'], 'Ana');
      expect(d['segundoNombre'], isNull);
      expect(d['curp'], 'HEGG560427MVZRRL04');
      expect(d['sexo'], 'Femenino');
      expect(d['nacionalidad'], 'Mexicana');
      expect(d['estadoCivil'], 'Union libre');
      expect(d['telefonoAlternativo'], isNull);
      expect(d['rangoIngreso'], r'$10,000 a $19,999');
      expect(d['correoElectronico'], 'ana@gmail.com');
      expect(d['password'], 'Segura123!');
      expect(
        RegExp(r'^\d{4}-\d{2}-\d{2}$')
            .hasMatch(d['fechaNacimiento']! as String),
        isTrue,
      );
      final dom = d['domicilio']! as Map;
      expect(dom['numeroInterior'], isNull);
      expect(dom['pais'], 'México');
      expect(dom['codigoPostal'], '06600');

      await tester.tap(find.text('Ir a iniciar sesión'));
      expect(volvio, 1);
    });

    testWidgets(
      'el código postal llena estado y municipio y ofrece las colonias',
      (tester) async {
        await abrir(tester, codigos: CodigoPostalFalso({'06600': centro}));
        await paso1(tester);
        await soloEmpresa(tester);
        expect(find.text('Paso 4 de 5'), findsOneWidget);

        await escribir(tester, 'codigoPostal', '06600');
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextFormField>(campo('estado')).controller!.text,
          'Ciudad de México',
        );
        expect(
          tester.widget<TextFormField>(campo('municipio')).controller!.text,
          'Cuauhtémoc',
        );

        await elegir(tester, 'colonia', 'Juárez');
        await escribir(tester, 'calle', 'Reforma');
        await escribir(tester, 'numeroExterior', '10');
        await elegir(tester, 'pais', 'México');
        await boton(tester, 'Continuar');
        expect(find.text('Acceso a tu cuenta'), findsOneWidget);
        await paso4(tester);
        await crearCuenta(tester);

        final dom = registro.enviados.single['domicilio']! as Map;
        expect(dom['codigoPostal'], '06600');
        expect(dom['estado'], 'Ciudad de México');
        expect(dom['municipio'], 'Cuauhtémoc');
        expect(dom['colonia'], 'Juárez');
      },
    );

    testWidgets(
      'un código postal desconocido deja capturar la colonia a mano',
      (tester) async {
        await abrir(tester, codigos: CodigoPostalFalso({}));
        await paso1(tester);
        await soloEmpresa(tester);

        await escribir(tester, 'codigoPostal', '99999');
        await tester.pumpAndSettle();

        expect(campo('colonia'), findsOneWidget);
        expect(
          tester.widget<TextFormField>(campo('colonia')).controller!.text,
          '',
        );
      },
    );

    testWidgets('el domicilio se puede omitir: viaja como null', (tester) async {
      await abrir(tester);
      await paso1(tester);
      expect(find.text('Paso 3 de 5'), findsOneWidget);
      expect(find.text('Omitir'), findsNothing); // la empresa es obligatoria
      await soloEmpresa(tester);
      expect(find.text('Paso 4 de 5'), findsOneWidget);
      await tester.tap(find.text('Omitir'));
      await tester.pumpAndSettle();
      expect(find.text('Acceso a tu cuenta'), findsOneWidget);
      expect(find.text('Omitir'), findsNothing); // el acceso sí es obligatorio
      await paso4(tester);
      await crearCuenta(tester);

      final d = registro.enviados.single;
      expect(d['empresa'], 'Acme SA');
      expect(d['ocupacion'], isNull);
      expect(d['rangoIngreso'], isNull);
      expect(d['domicilio'], isNull);
      expect(d['primerNombre'], 'Ana');
    });

    testWidgets('la empresa es obligatoria y no se puede omitir', (
      tester,
    ) async {
      await abrir(tester);
      await paso1(tester);
      await boton(tester, 'Continuar');
      expect(find.text('Paso 3 de 5'), findsOneWidget);
      expect(find.text('Este campo es obligatorio.'), findsOneWidget);
      expect(find.text('Omitir'), findsNothing);
    });

    testWidgets('Omitir el domicilio descarta lo escrito en ese paso', (
      tester,
    ) async {
      await abrir(tester);
      await paso1(tester);
      await soloEmpresa(tester);
      await escribir(tester, 'calle', 'Reforma');
      await tester.tap(find.text('Omitir'));
      await tester.pumpAndSettle();
      await paso4(tester);
      await crearCuenta(tester);
      expect(registro.enviados.single['domicilio'], isNull);
    });

    testWidgets('entrar y salir de un campo opcional no lo marca obligatorio', (
      tester,
    ) async {
      await abrir(tester);
      await paso1(tester);
      await tester.tap(campo('empresa'));
      await tester.pump();
      await tester.tap(campo('Ingreso mensual'));
      await tester.pump();
      await tester.tap(campo('empresa'));
      await tester.pump();
      expect(find.text('Este campo es obligatorio.'), findsNothing);
    });

    testWidgets('un domicilio a medias no avanza; vacío sí', (tester) async {
      await abrir(tester);
      await paso1(tester);
      await soloEmpresa(tester);
      await escribir(tester, 'calle', 'Reforma');
      await boton(tester, 'Continuar');
      expect(find.text('Paso 4 de 5'), findsOneWidget);
      expect(find.text('Este campo es obligatorio.'), findsWidgets);
      await escribir(tester, 'calle', '');
      await boton(tester, 'Continuar');
      expect(find.text('Acceso a tu cuenta'), findsOneWidget);
    });

    testWidgets('los errores se muestran al escribir, sin pulsar Continuar', (
      tester,
    ) async {
      await abrir(tester);
      await escribir(tester, 'primerNombre', 'A');
      await tester.pump();
      expect(find.text('Solo letras, de 2 a 50 caracteres.'), findsOneWidget);
      await escribir(tester, 'primerNombre', 'Alan');
      await tester.pump();
      expect(find.text('Solo letras, de 2 a 50 caracteres.'), findsNothing);

      await boton(tester, 'Continuar'); // no avanza: faltan datos del paso 1
      await pasoNombre(tester);
      await escribir(tester, 'curp', 'HEGG56');
      await escribir(tester, 'rfc', 'VECJ88');
      await escribir(tester, 'telefonoMovil', '551');
      await tester.pump();
      expect(find.text('Revisa la CURP: son 18 caracteres.'), findsOneWidget);
      expect(
        find.text('Revisa el RFC: son 12 o 13 caracteres.'),
        findsOneWidget,
      );
      expect(find.text('Debe tener 10 dígitos.'), findsOneWidget);
    });

    testWidgets(
      'la confirmación avisa al instante y se revalida si cambia la contraseña',
      (tester) async {
        await abrir(tester);
        await paso1(tester);
        await soloEmpresa(tester);
        await tester.tap(find.text('Omitir'));
        await tester.pumpAndSettle();
        await escribir(tester, 'password', 'Segura123!');
        await escribir(tester, 'confirmacion', 'Segura');
        await tester.pump();
        expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
        await escribir(tester, 'confirmacion', 'Segura123!');
        await tester.pump();
        expect(find.text('Las contraseñas no coinciden.'), findsNothing);
        // Cambiar la contraseña después deja la confirmación desactualizada: se avisa.
        await escribir(tester, 'password', 'Otra1234!');
        await tester.pump();
        expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      },
    );

    testWidgets('nacionalidad y país empiezan vacíos y la nacionalidad se exige', (
      tester,
    ) async {
      await abrir(tester);
      await pasoNombre(tester);
      String texto(String nombre) =>
          tester.widget<DropdownButtonFormField<String>>(
            find.descendant(
              of: campo(nombre),
              matching: find.byType(DropdownButtonFormField<String>),
            ),
          ).initialValue ??
          '';
      expect(texto('nacionalidad'), '');
      await escribir(tester, 'curp', 'hegg560427mvzrrl04');
      await escribir(tester, 'rfc', 'VECJ880326XXX');
      await escribir(tester, 'telefonoMovil', '5512345678');
      await boton(tester, 'Continuar');
      expect(find.text('Paso 2 de 5'), findsOneWidget);
      expect(find.text('Selecciona una opción.'), findsOneWidget);
      await elegir(tester, 'nacionalidad', 'Mexicana');
      await boton(tester, 'Continuar');
      expect(find.text('Paso 3 de 5'), findsOneWidget);
      await soloEmpresa(tester);
      // El país tampoco trae valor: omitir el domicilio no lo exige.
      await boton(tester, 'Continuar');
      expect(find.text('Acceso a tu cuenta'), findsOneWidget);
      await paso4(tester);
      await crearCuenta(tester);
      expect(registro.enviados.single['domicilio'], isNull);
    });

    testWidgets('cada campo con largo muestra su contador en vivo', (
      tester,
    ) async {
      await abrir(tester);
      await escribir(tester, 'primerNombre', 'A');
      await tester.pump();
      expect(find.text('1/50'), findsOneWidget);
      await escribir(tester, 'primerNombre', 'Ana');
      await tester.pump();
      expect(find.text('3/50'), findsOneWidget);
      await pasoNombre(tester);
      await escribir(tester, 'curp', 'hegg5604');
      await tester.pump();
      expect(find.text('8/18'), findsOneWidget);
      await escribir(tester, 'telefonoMovil', '55123');
      await tester.pump();
      expect(find.text('5/10'), findsOneWidget);
    });

    testWidgets('el teléfono absurdo se avisa al escribirlo', (tester) async {
      await abrir(tester);
      await pasoNombre(tester);
      await escribir(tester, 'telefonoMovil', '5555555555');
      await tester.pump();
      expect(find.textContaining('no parece real'), findsOneWidget);
      await escribir(tester, 'telefonoMovil', '5512345678');
      await tester.pump();
      expect(find.textContaining('no parece real'), findsNothing);
    });

    testWidgets('el estado civil es opcional', (tester) async {
      await abrir(tester);
      await pasoNombre(tester);
      expect(find.text('Estado civil (opcional)'), findsOneWidget);
      await elegir(tester, 'nacionalidad', 'Mexicana');
      await escribir(tester, 'curp', 'hegg560427mvzrrl04');
      await escribir(tester, 'rfc', 'VECJ880326XXX');
      await escribir(tester, 'telefonoMovil', '5512345678');
      await boton(tester, 'Continuar'); // sin elegir estado civil
      expect(find.text('Paso 3 de 5'), findsOneWidget);
      await soloEmpresa(tester);
      await tester.tap(find.text('Omitir'));
      await tester.pumpAndSettle();
      await paso4(tester);
      await crearCuenta(tester);
      expect(registro.enviados.single['estadoCivil'], isNull);
    });

    testWidgets('calle y colonia piden al menos 3 caracteres', (tester) async {
      await abrir(tester);
      await paso1(tester);
      await paso2(tester);
      await escribir(tester, 'calle', 'Re');
      await escribir(tester, 'colonia', 'Ce');
      await boton(tester, 'Continuar');
      expect(find.text('Paso 4 de 5'), findsOneWidget);
      expect(find.text('Mínimo 3 caracteres.'), findsNWidgets(2));
    });

    testWidgets('el primer nombre pide al menos 2 letras', (tester) async {
      await abrir(tester);
      await escribir(tester, 'primerNombre', 'A');
      await boton(tester, 'Continuar');
      expect(find.text('Solo letras, de 2 a 50 caracteres.'), findsOneWidget);
    });

    testWidgets(
      'la contraseña se limita a 12 caracteres y la confirmación tiene su ojito',
      (tester) async {
        await abrir(tester);
        await paso1(tester);
        await soloEmpresa(tester);
        await tester.tap(find.text('Omitir'));
        await tester.pumpAndSettle();
        await escribir(tester, 'password', 'Segura12345!XYZ');
        await tester.pump();
        expect(
          tester.widget<TextFormField>(campo('password')).controller!.text,
          'Segura12345!',
        );
        TextField conf() => tester.widget<TextField>(
          find.descendant(
            of: campo('confirmacion'),
            matching: find.byType(TextField),
          ),
        );
        expect(conf().obscureText, isTrue);
        await tester.tap(find.byTooltip('Mostrar confirmación'));
        await tester.pump();
        expect(conf().obscureText, isFalse);
        expect(find.byTooltip('Ocultar confirmación'), findsOneWidget);
      },
    );

    testWidgets('Atrás conserva lo escrito', (tester) async {
      await abrir(tester);
      await paso1(tester);
      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();
      expect(find.text('Paso 4 de 5'), findsNothing);
      expect(find.text('Paso 2 de 5'), findsOneWidget);
    });

    testWidgets(
      'el ojito muestra la contraseña y "hecho" en la confirmación envía',
      (tester) async {
        await abrir(tester);
        await paso1(tester);
        await paso2(tester);
        await paso3(tester);
        await paso4(tester);

        await tester.tap(find.byTooltip('Mostrar contraseña'));
        await tester.pump();
        expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);

        await tester.showKeyboard(campo('confirmacion'));
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        // "Hecho" ya no crea la cuenta: primero se manda el código al correo.
        expect(registro.codigosEnviados, ['ana@gmail.com']);
        expect(find.text('Verifica tu correo'), findsOneWidget);
        expect(registro.enviados, isEmpty);
      },
    );

    testWidgets('las contraseñas distintas bloquean el envío', (tester) async {
      await abrir(tester);
      await paso1(tester);
      await paso2(tester);
      await paso3(tester);
      await escribir(tester, 'correo', 'ana@gmail.com');
      await escribir(tester, 'password', 'Segura123!');
      await escribir(tester, 'confirmacion', 'Distinta123!');
      await boton(tester, 'Crear mi cuenta');
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      expect(registro.enviados, isEmpty);
    });

    testWidgets(
      'si el servidor rechaza, muestra el mensaje y permite reintentar',
      (tester) async {
        registro.error = const ApiException(
          409,
          'Ya están registrados: CURP y RFC.',
        );
        await abrir(tester, tamano: const Size(400, 2200));
        await paso1(tester);
        await paso2(tester);
        await paso3(tester);
        await paso4(tester);
        await crearCuenta(tester);
        expect(find.text('Ya están registrados: CURP y RFC.'), findsOneWidget);
        expect(find.text('Paso 5 de 5'), findsOneWidget);

        registro.error = null;
        await boton(tester, 'Verificar y crear cuenta');
        expect(find.text('¡Tu cuenta está lista!'), findsOneWidget);
        // El código se canjeó una sola vez: el reintento reutilizó el token.
        expect(registro.verificados, hasLength(1));
        expect(registro.tokensUsados, ['token-123456']);
      },
    );

    testWidgets(
      'el teléfono alternativo no puede ser el propio ni el móvil de otra cuenta',
      (tester) async {
        registro.repetidosEnServidor = ['telefonoAlternativo'];
        await abrir(tester);
        await pasoNombre(tester);
        await elegir(tester, 'Estado civil', 'Union libre');
        await elegir(tester, 'nacionalidad', 'Mexicana');
        await escribir(tester, 'curp', 'hegg560427mvzrrl04');
        await escribir(tester, 'rfc', 'VECJ880326XXX');
        await escribir(tester, 'telefonoMovil', '5512345678');

        await escribir(tester, 'telefonoAlternativo', '5512345678');
        await tester.pumpAndSettle();
        expect(
          find.text('Debe ser distinto al teléfono móvil.'),
          findsOneWidget,
        );
        await boton(tester, 'Continuar');
        expect(find.text('Paso 2 de 5'), findsOneWidget);

        await escribir(tester, 'telefonoAlternativo', '5587654321');
        await boton(tester, 'Continuar');
        expect(
          find.text('Este número es el móvil de otra cuenta.'),
          findsOneWidget,
        );
        expect(registro.consultas.single['telefonoAlternativo'], '5587654321');
        expect(find.text('Paso 2 de 5'), findsOneWidget);

        registro.repetidosEnServidor = [];
        await escribir(tester, 'telefonoAlternativo', '5521436587');
        await boton(tester, 'Continuar');
        expect(find.text('Paso 3 de 5'), findsOneWidget);
      },
    );

    testWidgets(
      'avisa en el paso de datos qué dato está repetido y deja corregirlo',
      (tester) async {
        registro.repetidosEnServidor = ['rfc', 'telefonoMovil'];
        await abrir(tester);
        await pasoNombre(tester);
        await pasoIdentidad(tester);

        expect(find.text('Paso 2 de 5'), findsOneWidget);
        expect(find.text('Este RFC ya está registrado.'), findsOneWidget);
        expect(find.text('Este teléfono ya está registrado.'), findsOneWidget);
        expect(find.text('Esta CURP ya está registrada.'), findsNothing);
        expect(registro.consultas.single, {
          'curp': 'HEGG560427MVZRRL04',
          'rfc': 'VECJ880326XXX',
          'telefonoMovil': '5512345678',
        });

        // Al corregir un dato desaparece su aviso; el otro permanece.
        await escribir(tester, 'telefonoMovil', '5566778899');
        await tester.pumpAndSettle();
        expect(find.text('Este teléfono ya está registrado.'), findsNothing);
        expect(find.text('Este RFC ya está registrado.'), findsOneWidget);

        // Mientras el RFC siga repetido no se avanza (sin volver a consultar).
        await boton(tester, 'Continuar');
        expect(find.text('Paso 2 de 5'), findsOneWidget);
        expect(registro.consultas, hasLength(1));

        await escribir(tester, 'rfc', 'VECJ880326YYY');
        registro.repetidosEnServidor = [];
        await boton(tester, 'Continuar');
        expect(find.text('Paso 3 de 5'), findsOneWidget);
      },
    );

    testWidgets('avisa en el paso de acceso que el correo está repetido', (
      tester,
    ) async {
      registro.repetidosEnServidor = ['correoElectronico'];
      await abrir(tester);
      await paso1(tester);
      await paso2(tester);
      await paso3(tester);
      await paso4(tester);
      await boton(tester, 'Crear mi cuenta');

      expect(
        find.text('Este correo ya está registrado. Inicia sesión o usa otro.'),
        findsOneWidget,
      );
      expect(find.text('Paso 5 de 5'), findsOneWidget);
      expect(registro.consultas.last, {'correoElectronico': 'ana@gmail.com'});
      expect(registro.enviados, isEmpty);
    });

    testWidgets('si falla la comprobación se queda en el paso con un aviso', (
      tester,
    ) async {
      registro.errorAlComprobar = const ConexionException();
      await abrir(tester);
      await pasoNombre(tester);
      await elegir(tester, 'Estado civil', 'Union libre');
      await elegir(tester, 'nacionalidad', 'Mexicana');
      await escribir(tester, 'curp', 'hegg560427mvzrrl04');
      await escribir(tester, 'rfc', 'VECJ880326XXX');
      await escribir(tester, 'telefonoMovil', '5512345678');
      await boton(tester, 'Continuar');
      expect(find.text('Paso 2 de 5'), findsOneWidget);
      expect(find.text(MensajesUsuario.sinConexion), findsOneWidget);
    });

    testWidgets('un error inesperado muestra un mensaje genérico', (
      tester,
    ) async {
      registro.error = StateError('boom');
      await abrir(tester);
      await paso1(tester);
      await paso2(tester);
      await paso3(tester);
      await paso4(tester);
      await crearCuenta(tester);
      expect(
        find.text('No fue posible crear tu cuenta. Inténtalo de nuevo.'),
        findsOneWidget,
      );
    });

    testWidgets('cada paso cabe en el viewport sin hacer scroll', (
      tester,
    ) async {
      await abrir(tester, tamano: const Size(591, 650));
      double extra() => tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .maxScrollExtent;

      // El nombre apila sus cuatro campos (con su contador) y puede hacer scroll.
      await pasoNombre(tester);
      expect(extra(), 0, reason: 'identidad');
      await pasoIdentidad(tester);
      expect(extra(), 0, reason: 'empresa');
      await paso2(tester);
      // El domicilio apila sus campos con más aire y sí puede hacer scroll.
      await paso3(tester);
      expect(extra(), 0, reason: 'acceso');
    });

    testWidgets('pide el código al correo, lo canjea y registra con el token', (
      tester,
    ) async {
      await abrir(tester);
      await paso1(tester);
      await paso2(tester);
      await paso3(tester);
      await paso4(tester);
      await boton(tester, 'Crear mi cuenta');

      expect(find.text('Verifica tu correo'), findsOneWidget);
      expect(find.text('Paso 5 de 5'), findsOneWidget);
      expect(find.textContaining('ana@gmail.com'), findsOneWidget);
      expect(registro.codigosEnviados, ['ana@gmail.com']);
      expect(registro.enviados, isEmpty);

      await escribir(tester, 'codigo', '12');
      await boton(tester, 'Verificar y crear cuenta');
      expect(find.text('Debe tener 6 dígitos.'), findsOneWidget);
      expect(registro.verificados, isEmpty);

      await escribir(tester, 'codigo', '123456');
      await boton(tester, 'Verificar y crear cuenta');
      expect(find.text('¡Tu cuenta está lista!'), findsOneWidget);
      expect(registro.verificados, [('ana@gmail.com', '123456')]);
      expect(registro.tokensUsados, ['token-123456']);
      expect(registro.enviados.single['correoElectronico'], 'ana@gmail.com');
    });

    testWidgets('un código incorrecto muestra el aviso y deja corregirlo', (
      tester,
    ) async {
      registro.errorAlVerificar = const ApiException(
        401,
        'Código de verificación incorrecto',
      );
      await abrir(tester);
      await paso1(tester);
      await paso2(tester);
      await paso3(tester);
      await paso4(tester);
      await crearCuenta(tester, codigo: '000000');
      expect(find.text('Código de verificación incorrecto'), findsOneWidget);
      expect(find.text('Verifica tu correo'), findsOneWidget);
      expect(registro.enviados, isEmpty);

      registro.errorAlVerificar = null;
      await escribir(tester, 'codigo', '654321');
      await boton(tester, 'Verificar y crear cuenta');
      expect(find.text('¡Tu cuenta está lista!'), findsOneWidget);
      expect(registro.tokensUsados, ['token-654321']);
    });

    testWidgets('si no se puede mandar el código se queda en el acceso', (
      tester,
    ) async {
      registro.errorAlEnviarCodigo = const ApiException(
        502,
        'No pudimos enviar el correo; inténtalo de nuevo',
      );
      await abrir(tester);
      await paso1(tester);
      await paso2(tester);
      await paso3(tester);
      await paso4(tester);
      await boton(tester, 'Crear mi cuenta');

      expect(
        find.text('No pudimos enviar el correo; inténtalo de nuevo'),
        findsOneWidget,
      );
      expect(find.text('Acceso a tu cuenta'), findsOneWidget);
      expect(find.text('Verifica tu correo'), findsNothing);
    });

    testWidgets('reenviar manda otro código y Atrás no pide uno nuevo', (
      tester,
    ) async {
      await abrir(tester);
      await paso1(tester);
      await paso2(tester);
      await paso3(tester);
      await paso4(tester);
      await boton(tester, 'Crear mi cuenta');

      await tester.tap(find.text('Reenviar código'));
      await tester.pumpAndSettle();
      expect(registro.codigosEnviados, hasLength(2));

      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();
      expect(find.text('Acceso a tu cuenta'), findsOneWidget);

      await boton(tester, 'Crear mi cuenta');
      expect(find.text('Verifica tu correo'), findsOneWidget);
      expect(
        registro.codigosEnviados,
        hasLength(2),
      ); // mismo correo: sigue valiendo
    });

    testWidgets('el enlace inferior regresa al login', (tester) async {
      await abrir(tester);
      await tester.tap(find.text('¿Ya tienes cuenta? Inicia sesión'));
      expect(volvio, 1);
    });
  });

  group('Login → crear cuenta', () {
    testWidgets('la sección aparece solo si hay destino y lo invoca', (
      tester,
    ) async {
      final sesion = SesionController(
        gateway: GatewayFalso(),
        almacen: AlmacenFalso(),
      );
      addTearDown(sesion.dispose);
      tester.view.physicalSize = const Size(500, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LoginPage(sesion: sesion),
        ),
      );
      expect(find.text('Crear cuenta'), findsNothing);

      var abierto = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: LoginPage(sesion: sesion, alCrearCuenta: () => abierto++),
        ),
      );
      await tester.tap(find.text('Crear cuenta'));
      expect(abierto, 1);
    });
  });
}
