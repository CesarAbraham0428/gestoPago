import 'package:flutter/services.dart';

/// Texto libre solo con letras (con acentos y ñ), números y, si se permite,
/// un espacio entre palabras. Primera barrera contra la inyección SQL desde los
/// formularios: comillas, punto y coma, guiones, paréntesis y demás símbolos
/// nunca llegan a la API. El servidor sigue siendo la autoridad (consultas
/// parametrizadas).
class TextoSeguro {
  const TextoSeguro._(); // coverage:ignore-line

  static const _clase = 'A-Za-z0-9ÁÉÍÓÚÜÑáéíóúüñ';
  static const _letras = 'A-Za-zÁÉÍÓÚÜÑáéíóúüñ';
  static final _letraONumero = RegExp('[$_clase]');
  static final _letra = RegExp('[$_letras]');
  static final _digito = RegExp(r'\d');
  // Palabras separadas por un solo espacio. Un espacio al final se tolera (se está
  // escribiendo la siguiente palabra): al enviar los formularios recortan el texto.
  static final _valido = RegExp('^([$_clase]+( [$_clase]+)*)?\$');
  static final _validoLetras = RegExp('^([$_letras]+( [$_letras]+)*)?\$');

  static const avisoSimbolos = 'No se permiten símbolos ni caracteres especiales.';
  static const avisoSinEspacios = 'Este campo no admite espacios.';
  static const avisoEspacioInicial = 'No puede empezar con espacio.';
  static const avisoEspacioDoble = 'Solo un espacio entre palabras.';
  static const avisoSinNumeros = 'Este campo no admite números, solo letras.';
  static const avisoMonto = 'Solo números y un punto decimal.';
  static const avisoSoloNumeros = 'Solo se permiten números.';
  static String avisoMaximo(int max, {bool digitos = false}) =>
      'Máximo $max ${digitos ? 'dígitos' : 'caracteres'}.';

  /// Valida el texto: palabras de letras y números con un solo espacio entre ellas.
  static String? validar(String? v) =>
      _valido.hasMatch((v ?? '').trimRight())
      ? null
      : 'Solo letras y números, con un espacio entre palabras.';

  /// Como [validar] pero sin números: solo letras con un espacio entre palabras.
  static String? validarLetras(String? v) =>
      _validoLetras.hasMatch((v ?? '').trimRight())
      ? null
      : 'Solo letras, con un espacio entre palabras.';

  /// Impide escribir o pegar lo que no sea letra o número y [alRechazar] recibe
  /// el motivo en cuanto se descarta algo (null cuando lo escrito es válido).
  /// Con [espacios] admite uno entre palabras: nunca al inicio ni dos seguidos.
  /// [max] corta el texto y avisa. Con [numeros] en false solo admite letras.
  static TextInputFormatter formato({
    bool espacios = false,
    bool numeros = true,
    int? max,
    void Function(String? aviso)? alRechazar,
  }) => _Formato(
    (c) => (numeros ? _letraONumero : _letra).hasMatch(c),
    espacios: espacios,
    max: max,
    alRechazar: alRechazar,
    avisoCaracter: avisoSimbolos,
    avisoDigito: numeros ? null : avisoSinNumeros,
  );

  /// Importe: dígitos con un solo punto (o coma) y hasta 2 decimales.
  static TextInputFormatter monto({
    int? max,
    void Function(String? aviso)? alRechazar,
  }) => _FormatoMonto(max: max, alRechazar: alRechazar);

  /// Solo dígitos, con el mismo aviso al descartar otra cosa.
  static TextInputFormatter soloNumeros({
    int? max,
    void Function(String? aviso)? alRechazar,
  }) => _Formato(
    (c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57,
    espacios: false,
    max: max,
    alRechazar: alRechazar,
    avisoCaracter: avisoSoloNumeros,
    digitos: true,
  );
}

class _Formato extends TextInputFormatter {
  _Formato(
    this._permitido, {
    required this.espacios,
    required this.max,
    required this.alRechazar,
    required this.avisoCaracter,
    this.avisoDigito,
    this.digitos = false,
  });

  final bool Function(String caracter) _permitido;
  final bool espacios;
  final int? max;
  final void Function(String? aviso)? alRechazar;
  final String avisoCaracter;
  final String? avisoDigito;
  final bool digitos;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue anterior,
    TextEditingValue nuevo,
  ) {
    final texto = nuevo.text;
    final cursor = nuevo.selection.isValid
        ? nuevo.selection.extentOffset.clamp(0, texto.length)
        : texto.length;
    final limpio = StringBuffer();
    var antesDelCursor = 0;
    var previoEspacio = true; // al inicio también cuenta: no se empieza con espacio
    String? aviso;
    final letras = texto.split('');
    for (var i = 0; i < letras.length; i++) {
      final c = letras[i];
      var conserva = false;
      if (_permitido(c)) {
        conserva = true;
        previoEspacio = false;
      } else if (c == ' ') {
        if (!espacios) {
          aviso ??= TextoSeguro.avisoSinEspacios;
        } else if (previoEspacio) {
          aviso ??= limpio.isEmpty
              ? TextoSeguro.avisoEspacioInicial
              : TextoSeguro.avisoEspacioDoble;
        } else {
          conserva = true;
          previoEspacio = true;
        }
      } else if (avisoDigito != null && TextoSeguro._digito.hasMatch(c)) {
        aviso ??= avisoDigito;
      } else {
        aviso = avisoCaracter; // el motivo principal gana sobre el de los espacios
      }
      if (conserva) {
        limpio.write(c);
        if (i < cursor) antesDelCursor++;
      }
    }
    var resultado = limpio.toString();
    if (max != null && resultado.length > max!) {
      resultado = resultado.substring(0, max);
      antesDelCursor = antesDelCursor.clamp(0, max!);
      aviso ??= TextoSeguro.avisoMaximo(max!, digitos: digitos);
    }
    alRechazar?.call(aviso);
    if (resultado == texto) return nuevo;
    return TextEditingValue(
      text: resultado,
      selection: TextSelection.collapsed(offset: antesDelCursor),
    );
  }
}

/// Importe: solo dígitos y un separador decimal, con a lo más 2 decimales.
class _FormatoMonto extends TextInputFormatter {
  _FormatoMonto({required this.max, required this.alRechazar});

  final int? max;
  final void Function(String? aviso)? alRechazar;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue anterior,
    TextEditingValue nuevo,
  ) {
    final texto = nuevo.text;
    final cursor = nuevo.selection.isValid
        ? nuevo.selection.extentOffset.clamp(0, texto.length)
        : texto.length;
    final limpio = StringBuffer();
    var antesDelCursor = 0;
    var separador = false;
    var decimales = 0;
    String? aviso;
    for (var i = 0; i < texto.length; i++) {
      final c = texto[i];
      var conserva = false;
      if (c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57) {
        if (separador && decimales >= 2) {
          aviso ??= 'Máximo 2 decimales.';
        } else {
          conserva = true;
          if (separador) decimales++;
        }
      } else if ((c == '.' || c == ',') && !separador) {
        conserva = true;
        separador = true;
      } else {
        aviso = TextoSeguro.avisoMonto;
      }
      if (conserva) {
        limpio.write(c);
        if (i < cursor) antesDelCursor++;
      }
    }
    var resultado = limpio.toString();
    if (max != null && resultado.length > max!) {
      resultado = resultado.substring(0, max);
      antesDelCursor = antesDelCursor.clamp(0, max!);
      aviso ??= TextoSeguro.avisoMaximo(max!, digitos: true);
    }
    alRechazar?.call(aviso);
    if (resultado == texto) return nuevo;
    return TextEditingValue(
      text: resultado,
      selection: TextSelection.collapsed(offset: antesDelCursor),
    );
  }
}
