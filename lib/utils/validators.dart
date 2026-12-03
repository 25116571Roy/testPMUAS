/// Client-side input validation and sanitization utilities (MP-PM-03 & MP-PM-06).
class Validators {
  Validators._();

  static final RegExp _unsafeTagsRegex = RegExp(r'<[^>]*>');
  static final RegExp _allowedTextRegex = RegExp(r'^[a-zA-Z0-9 _\-]+$');

  /// Strips HTML/script-like tags and trims surrounding whitespace.
  static String sanitize(String input) {
    return input.replaceAll(_unsafeTagsRegex, '').trim();
  }

  /// Validates the Lab Subject Name entered in the Subject Profile form.
  static String? validateSubjectName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Subject name cannot be empty';
    }
    final cleaned = sanitize(value);
    if (cleaned != value.trim()) {
      return 'HTML or script tags are not allowed';
    }
    if (cleaned.length < 3 || cleaned.length > 20) {
      return 'Subject name must be 3–20 characters';
    }
    if (!_allowedTextRegex.hasMatch(cleaned)) {
      return 'Use only letters, numbers, spaces, - or _';
    }
    return null;
  }

  /// Validates the Lab Experiment Tag (e.g., LAB-A).
  static String? validateSubjectTag(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Lab tag cannot be empty';
    }
    final cleaned = sanitize(value);
    if (cleaned != value.trim()) {
      return 'HTML or script tags are not allowed';
    }
    if (cleaned.length < 2 || cleaned.length > 10) {
      return 'Lab tag must be 2–10 characters';
    }
    if (!_allowedTextRegex.hasMatch(cleaned)) {
      return 'Use only letters, numbers, spaces, - or _';
    }
    return null;
  }
}
