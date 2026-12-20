/// Client-side validation. The server enforces its own rules as well.
abstract final class CredentialsValidator {
  static const int minPasswordLength = 8;

  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Escribe tu correo';
    if (!_email.hasMatch(v)) return 'Correo no válido';
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.length < minPasswordLength) {
      return 'Mínimo $minPasswordLength caracteres';
    }
    return null;
  }

  static String? displayName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Escribe tu nombre';
    if (v.length > 80) return 'Máximo 80 caracteres';
    return null;
  }

  static String? accountName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Ponle un nombre a la cuenta';
    if (v.length > 60) return 'Máximo 60 caracteres';
    return null;
  }
}
