import 'package:flutter/widgets.dart';

import '../catalogos/codigo_postal.dart';

/// Al completar los 5 dígitos del código postal consulta [repo] y llena estado y municipio; las colonias
/// quedan en [colonias] para ofrecerlas como lista. Si no hay datos (código inexistente o sin servicio),
/// [colonias] queda vacía y el domicilio se captura a mano. Notifica al cambiar [colonias].
class AutocompletadoDomicilio extends ChangeNotifier {
  AutocompletadoDomicilio({
    required this.repo,
    required this.codigoPostal,
    required this.estado,
    required this.municipio,
    required this.colonia,
  }) {
    codigoPostal.addListener(_alCambiar);
    // Un domicilio ya guardado: solo se cargan las colonias, sin pisar lo que el usuario capturó.
    if (_cp.length == 5) {
      _ultimo = _cp;
      _buscar(_cp, respetarCaptura: true);
    }
  }

  final CodigoPostalRepository repo;
  final TextEditingController codigoPostal;
  final TextEditingController estado;
  final TextEditingController municipio;
  final TextEditingController colonia;

  List<String> colonias = const [];
  String _ultimo = '';
  bool _cerrado = false;

  String get _cp => codigoPostal.text.trim();

  void _alCambiar() {
    if (_cp == _ultimo) return;
    _ultimo = _cp;
    if (_cp.length == 5) {
      _buscar(_cp);
    } else if (colonias.isNotEmpty) {
      colonias = const [];
      notifyListeners();
    }
  }

  Future<void> _buscar(String cp, {bool respetarCaptura = false}) async {
    DatosCodigoPostal? datos;
    try {
      datos = await repo.consultar(cp);
    } on Object {
      datos = null;
    }
    // Otro código se tecleó mientras llegaba la respuesta: esta ya no sirve.
    if (_cerrado || cp != _ultimo) return;
    if (datos == null) {
      if (colonias.isNotEmpty) {
        colonias = const [];
        notifyListeners();
      }
      return;
    }
    if (!respetarCaptura) {
      estado.text = datos.estado;
      municipio.text = datos.municipio;
      if (!datos.colonias.contains(colonia.text)) {
        colonia.text = datos.colonias.length == 1 ? datos.colonias.first : '';
      }
    }
    colonias = datos.colonias;
    notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    codigoPostal.removeListener(_alCambiar);
    super.dispose();
  }
}
