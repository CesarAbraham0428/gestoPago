/// Validaciones previas al envío. Replican las reglas de `LoginRequest` de la
/// API para evitar viajes inútiles; el servidor sigue siendo la autoridad.
class ValidadoresCredenciales {
  const ValidadoresCredenciales._(); // coverage:ignore-line

  static String? correo(String? valor) {
    final texto = (valor ?? '').trim();
    if (texto.isEmpty) return 'Escribe tu correo electrónico.';
    return estructuraCorreo(texto);
  }

  /// Dice qué parte del correo está mal (espacios, `@`, nombre, dominio o
  /// terminación); `null` si la forma es correcta. Lo comparten el acceso y el
  /// registro. [texto] ya viene recortado y no vacío.
  static String? estructuraCorreo(String texto) {
    if (texto.length > 100) {
      return 'El correo no puede tener más de 100 caracteres.';
    }
    if (RegExp(r'\s').hasMatch(texto)) {
      return 'El correo no puede tener espacios.';
    }
    final arrobas = '@'.allMatches(texto).length;
    if (arrobas == 0) return 'Falta la @ en el correo.';
    if (arrobas > 1) return 'El correo solo puede tener una @.';
    final partes = texto.split('@');
    if (partes[0].isEmpty) return 'Falta el nombre antes de la @.';
    final dominio = partes[1];
    if (dominio.isEmpty) return 'Falta el dominio después de la @.';
    if (!dominio.contains('.')) {
      return 'Al dominio le falta la terminación, como .com o .mx.';
    }
    if (dominio.startsWith('.') ||
        dominio.endsWith('.') ||
        dominio.contains('..')) {
      return 'El dominio tiene un punto mal colocado.';
    }
    if (dominio.split('.').last.length < 2) {
      return 'La terminación del dominio es demasiado corta.';
    }
    return null;
  }

  /// Código de un solo uso del segundo factor: exactamente 6 dígitos.
  static String? codigo(String? valor) {
    final texto = (valor ?? '').trim();
    if (texto.isEmpty) {
      return 'Escribe el código que muestra tu app de autenticación.';
    }
    if (!RegExp(r'^\d{6}$').hasMatch(texto)) {
      return 'El código tiene 6 dígitos.';
    }
    return null;
  }

  static String? password(String? valor) {
    final texto = valor ?? '';
    if (texto.isEmpty) return 'Escribe tu contraseña.';
    if (texto.length > 72) {
      return 'La contraseña no puede tener más de 72 caracteres.';
    }
    return null;
  }
}
