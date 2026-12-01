import '../../core/validation/texto_seguro.dart';
import 'validadores_credenciales.dart';

/// Validaciones previas al envío del registro. Replican las reglas de
/// `ClienteRequest` de la API para evitar viajes inútiles; el servidor sigue
/// siendo la autoridad.
class ValidadoresRegistro {
  const ValidadoresRegistro._(); // coverage:ignore-line

  static const _obligatorio = 'Este campo es obligatorio.';

  static final _letras = RegExp(r'^[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+$');
  static final _curp = RegExp(
    r'^[A-Z][AEIOUX][A-Z]{2}[0-9]{2}(0[1-9]|1[0-2])(0[1-9]|[12][0-9]|3[01])[HM]'
    r'(AS|BC|BS|CC|CL|CM|CS|CH|DF|DG|GT|GR|HG|JC|MC|MN|MS|NT|NL|OC|PL|QT|QR|SP|SL|SR|TC|TS|TL|VZ|YN|ZS|NE)'
    r'[B-DF-HJ-NP-TV-Z]{3}[A-Z0-9][0-9]$',
  );
  static final _rfc = RegExp(
    r'^[A-ZÑ&]{3,4}[0-9]{2}(0[1-9]|1[0-2])(0[1-9]|[12][0-9]|3[01])[A-Z0-9]{3}$',
  );

  /// [letras] no admite números (nombres de calle, colonia, municipio, estado, empresa).
  static String? requerido(
    String? v, {
    int min = 1,
    int max = 250,
    bool letras = false,
  }) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return _obligatorio;
    final inseguro = letras
        ? TextoSeguro.validarLetras(v)
        : TextoSeguro.validar(v);
    if (inseguro != null) return inseguro;
    if (t.length < min) return 'Mínimo $min caracteres.';
    return t.length > max ? 'Máximo $max caracteres.' : null;
  }

  /// Domicilio (registro y perfil comparten estas reglas, igual que `DomicilioRequest`):
  /// calle, colonia, municipio y estado: solo letras, de 3 a 100 caracteres.
  static String? textoDomicilio(String? v) =>
      requerido(v, min: 3, max: 100, letras: true);

  /// Empresa: letras y números, hasta 50 caracteres (hay razones sociales con cifras).
  static String? empresa(String? v) => requerido(v, max: 50);

  /// Número exterior (obligatorio) o interior ([opcional]): de 1 a 10 caracteres.
  static String? numeroDomicilio(String? v, {bool opcional = false}) {
    if ((v ?? '').trim().isEmpty && opcional) return null;
    return requerido(v, max: 10);
  }

  /// Nombre o apellido: solo letras (sin espacios), de [min] a 50 caracteres.
  /// Nombres y apellidos piden 2 por defecto.
  static String? nombre(String? v, {bool opcional = false, int min = 2}) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return opcional ? null : _obligatorio;
    return t.length >= min && t.length <= 50 && _letras.hasMatch(v!)
        ? null
        : 'Solo letras, de $min a 50 caracteres.';
  }

  static String? curp(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return _obligatorio;
    return _curp.hasMatch(t.toUpperCase())
        ? null
        : 'Revisa la CURP: son 18 caracteres.';
  }

  static String? rfc(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return _obligatorio;
    return _rfc.hasMatch(t.toUpperCase())
        ? null
        : 'Revisa el RFC: son 12 o 13 caracteres.';
  }

  static String? telefono(String? v, {bool opcional = false}) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return opcional ? null : _obligatorio;
    if (!RegExp(r'^\d{10}$').hasMatch(t)) return 'Debe tener 10 dígitos.';
    if (t.startsWith('0') || t.startsWith('1')) {
      return 'Un teléfono no empieza con 0 ni con 1.';
    }
    return _telefonoAbsurdo(t)
        ? 'Ese número no parece real: no uses dígitos repetidos ni consecutivos.'
        : null;
  }

  /// Misma regla que `TelefonoValidator` de la API: menos de 3 dígitos distintos
  /// (5555555555, 5151515151) o una escalera completa (2345678901, 9876543210).
  static bool _telefonoAbsurdo(String t) {
    final d = t.codeUnits;
    if (d.toSet().length < 3) return true;
    final paso = (d[1] - d[0] + 10) % 10;
    return (paso == 1 || paso == 9) &&
        [for (var i = 1; i < d.length; i++) (d[i] - d[i - 1] + 10) % 10]
            .every((p) => p == paso);
  }

  /// Teléfono alternativo (opcional): 10 dígitos y distinto del [movil] propio.
  /// Que no sea el móvil de otra cuenta lo decide el servidor.
  static String? telefonoAlternativo(String? v, String movil) {
    final error = telefono(v, opcional: true);
    if (error != null) return error;
    return (v ?? '').trim() == movil.trim() && movil.trim().isNotEmpty
        ? 'Debe ser distinto al teléfono móvil.'
        : null;
  }

  /// Código de 6 dígitos que se manda al correo para verificarlo.
  static String? codigoCorreo(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return _obligatorio;
    return RegExp(r'^\d{6}$').hasMatch(t) ? null : 'Debe tener 6 dígitos.';
  }

  static String? codigoPostal(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return _obligatorio;
    return RegExp(r'^\d{5}$').hasMatch(t) ? null : 'Debe tener 5 dígitos.';
  }

  /// Correo con la misma regla que la restricción `ck_clientes_correo` de la
  /// base de datos (el servidor además aplica `@Email` de Jakarta).
  /// Más estricta que la de la base de datos: sin comillas, `;`, `=` ni demás símbolos.
  static final _correo = RegExp(
    r'^[A-Za-z0-9._-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$',
  );

  /// [soloComunes]: solo correos de los proveedores más usados (el registro). Los
  /// filtros de clientes usan la misma función sin esa restricción.
  static String? correo(String? v, {bool soloComunes = false}) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return _obligatorio;
    final estructura = ValidadoresCredenciales.estructuraCorreo(t);
    if (estructura != null) return estructura;
    if (!_correo.hasMatch(t)) {
      return 'Usa solo letras, números, punto, guion y guion bajo.';
    }
    return !soloComunes ||
            _dominiosComunes.contains(t.split('@').last.toLowerCase())
        ? null
        : 'Usa un correo de Gmail, Outlook, Hotmail, Yahoo o iCloud.';
  }

  static const _dominiosComunes = {
    'gmail.com',
    'outlook.com',
    'outlook.es',
    'hotmail.com',
    'hotmail.es',
    'live.com',
    'live.com.mx',
    'msn.com',
    'yahoo.com',
    'yahoo.com.mx',
    'yahoo.es',
    'icloud.com',
    'me.com',
    'proton.me',
    'protonmail.com',
  };

  /// Fecha de nacimiento más reciente permitida: hace exactamente 18 años
  /// (igual que `minusYears(18)` del servidor; el 29 de febrero cae en el 28).
  static DateTime fechaMaximaNacimiento(DateTime hoy) {
    final anio = hoy.year - 18;
    final bisiesto = (anio % 4 == 0 && anio % 100 != 0) || anio % 400 == 0;
    final dia = hoy.month == 2 && hoy.day == 29 && !bisiesto ? 28 : hoy.day;
    return DateTime(anio, hoy.month, dia);
  }

  static String? fechaNacimiento(DateTime? fecha, {DateTime? hoy}) {
    if (fecha == null) {
      return 'Selecciona tu fecha de nacimiento (18 años o más).';
    }
    return fecha.isAfter(fechaMaximaNacimiento(hoy ?? DateTime.now()))
        ? 'Debes tener al menos 18 años.'
        : null;
  }

  /// Cada requisito de la contraseña con su cumplimiento, para mostrarlos en vivo.
  static List<(String, bool)> requisitosPassword(String p) => [
    ('8 a 12 caracteres', p.length >= 8 && p.length <= 12),
    ('Mayúscula', RegExp('[A-Z]').hasMatch(p)),
    ('Minúscula', RegExp('[a-z]').hasMatch(p)),
    ('Número', RegExp('[0-9]').hasMatch(p)),
    ('Especial', RegExp(r'[^A-Za-z0-9\s]').hasMatch(p)),
  ];

  static String? password(String? v) {
    final p = v ?? '';
    if (p.isEmpty) return _obligatorio;
    return requisitosPassword(p).every((r) => r.$2)
        ? null
        : 'La contraseña no cumple todos los requisitos.';
  }

  static String? confirmacion(String? v, String password) {
    if ((v ?? '').isEmpty) return _obligatorio;
    return v == password ? null : 'Las contraseñas no coinciden.';
  }
}
