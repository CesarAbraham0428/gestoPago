import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/catalogos/api_codigo_postal_repository.dart';
import 'package:frontend/core/catalogos/codigo_postal.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/ui/autocompletado_domicilio.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/falsos.dart';

void main() {
  group('ApiCodigoPostalRepository', () {
    ApiCodigoPostalRepository repo(
      http.Response Function(http.Request) respuesta,
      List<String> pedidos,
    ) => ApiCodigoPostalRepository(
      ApiClient(
        baseUrl: 'http://api',
        client: MockClient((r) async {
          pedidos.add('${r.method} ${r.url.path}');
          return respuesta(r);
        }),
      ),
    );

    http.Response ok(Object datos) => http.Response(
      jsonEncode({'codigo': 0, 'mensaje': 'ok', 'datos': datos}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    test('lee estado, municipio y colonias, y no repite la consulta', () async {
      final pedidos = <String>[];
      final r = repo(
        (_) => ok({
          'codigoPostal': '06600',
          'estado': 'Ciudad de México',
          'municipio': 'Cuauhtémoc',
          'colonias': ['Centro', 'Juárez'],
        }),
        pedidos,
      );

      final d = await r.consultar('06600');
      await r.consultar('06600');

      expect(d!.estado, 'Ciudad de México');
      expect(d.municipio, 'Cuauhtémoc');
      expect(d.colonias, ['Centro', 'Juárez']);
      expect(pedidos, ['GET /codigos-postales/06600']);
    });

    test('código inexistente o sin servicio devuelve null', () async {
      final r = repo(
        (_) => http.Response(
          jsonEncode({
            'codigo': 1,
            'mensaje': 'No encontramos ese código postal',
          }),
          404,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
        [],
      );

      expect(await r.consultar('00000'), isNull);
    });

    test('una respuesta incompleta no se usa', () async {
      expect(
        await repo(
          (_) => ok({'estado': 'X', 'municipio': 'Y', 'colonias': []}),
          [],
        ).consultar('06600'),
        isNull,
      );
      expect(
        await repo((_) => ok({'estado': 'X'}), []).consultar('06600'),
        isNull,
      );
    });
  });

  group('AutocompletadoDomicilio', () {
    late TextEditingController cp, estado, municipio, colonia;
    late CodigoPostalFalso repo;

    setUp(() {
      cp = TextEditingController();
      estado = TextEditingController();
      municipio = TextEditingController();
      colonia = TextEditingController();
      repo = CodigoPostalFalso({'06600': centro});
    });

    AutocompletadoDomicilio crear() => AutocompletadoDomicilio(
      repo: repo,
      codigoPostal: cp,
      estado: estado,
      municipio: municipio,
      colonia: colonia,
    );

    test(
      'con 5 dígitos llena estado y municipio y ofrece las colonias',
      () async {
        final auto = crear();
        cp.text = '0660';
        await Future<void>.delayed(Duration.zero);
        expect(repo.consultas, isEmpty);

        cp.text = '06600';
        await Future<void>.delayed(Duration.zero);

        expect(estado.text, 'Ciudad de México');
        expect(municipio.text, 'Cuauhtémoc');
        expect(auto.colonias, ['Centro', 'Juárez']);
        expect(colonia.text, ''); // hay que elegir una
        auto.dispose();
      },
    );

    test('una sola colonia queda elegida', () async {
      repo.datos['01000'] = const DatosCodigoPostal(
        estado: 'Ciudad de México',
        municipio: 'Álvaro Obregón',
        colonias: ['San Ángel'],
      );
      final auto = crear();

      cp.text = '01000';
      await Future<void>.delayed(Duration.zero);

      expect(colonia.text, 'San Ángel');
      auto.dispose();
    });

    test('al borrar un dígito se vacía la lista; un código desconocido deja el domicilio a mano', () async {
      final auto = crear();
      cp.text = '06600';
      await Future<void>.delayed(Duration.zero);
      expect(auto.colonias, isNotEmpty);

      cp.text = '0660';
      expect(auto.colonias, isEmpty);

      estado.text = 'Mi estado';
      cp.text = '99999';
      await Future<void>.delayed(Duration.zero);
      expect(auto.colonias, isEmpty);
      expect(estado.text, 'Mi estado'); // lo capturado no se pisa
      auto.dispose();
    });

    test('una respuesta tardía de otro código no pisa la actual', () async {
      repo.datos['01000'] = const DatosCodigoPostal(
        estado: 'Otro',
        municipio: 'Otro',
        colonias: ['Otra'],
      );
      final auto = crear();
      repo.espera = Completer<void>();
      cp.text = '01000';
      cp.text = '0100';
      repo.espera!.complete();
      await Future<void>.delayed(Duration.zero);

      expect(estado.text, '');
      expect(auto.colonias, isEmpty);
      auto.dispose();
    });

    test('un domicilio ya guardado conserva lo capturado y solo carga las colonias', () async {
      cp.text = '06600';
      estado.text = 'CDMX';
      colonia.text = 'Roma';
      final auto = crear();
      await Future<void>.delayed(Duration.zero);

      expect(estado.text, 'CDMX');
      expect(colonia.text, 'Roma');
      expect(auto.colonias, ['Centro', 'Juárez']);
      auto.dispose();
    });

    test('si el repositorio falla el domicilio sigue a mano', () async {
      final auto = AutocompletadoDomicilio(
        repo: _Roto(),
        codigoPostal: cp,
        estado: estado,
        municipio: municipio,
        colonia: colonia,
      );
      cp.text = '06600';
      await Future<void>.delayed(Duration.zero);

      expect(auto.colonias, isEmpty);
      auto.dispose();
    });
  });
}

class _Roto implements CodigoPostalRepository {
  @override
  Future<DatosCodigoPostal?> consultar(String codigoPostal) =>
      throw Exception('sin red');
}
