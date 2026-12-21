/// Small, dependency-free input validators shared by screens and tests.
abstract final class Validators {
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _bundleId = RegExp(r'^[A-Za-z][A-Za-z0-9-]*(\.[A-Za-z][A-Za-z0-9-]*)+$');
  static final RegExp _safeFileName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$');

  static String? required(String? value, {String label = 'Value'}) {
    if (value == null || value.trim().isEmpty) return '$label is required.';
    return null;
  }

  static String? email(String? value) {
    final base = required(value, label: 'Email');
    if (base != null) return base;
    return _email.hasMatch(value!.trim()) ? null : 'Enter a valid email address.';
  }

  static String? url(String? value) {
    final base = required(value, label: 'URL');
    if (base != null) return base;
    final uri = Uri.tryParse(value!.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'Enter a full URL, for example https://example.com.';
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return 'Only http and https URLs are supported.';
    }
    return null;
  }

  static String? bundleIdentifier(String? value) {
    final base = required(value, label: 'Bundle identifier');
    if (base != null) return base;
    return _bundleId.hasMatch(value!.trim())
        ? null
        : 'Use a reverse-DNS identifier such as com.example.app.';
  }

  static String? fileName(String? value) {
    final base = required(value, label: 'File name');
    if (base != null) return base;
    final name = value!.trim();
    if (name == '.' || name == '..' || name.contains('/') || name.contains(r'\')) {
      return 'File names cannot contain path separators.';
    }
    if (!_safeFileName.hasMatch(name)) {
      return 'Use letters, digits, dots, dashes or underscores (max 64 characters).';
    }
    return null;
  }

  static bool isValidJson(String? value) => value != null && value.trim().isNotEmpty;
}
