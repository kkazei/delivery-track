/// Philippine Peso formatting and parsing using integer centavos only.
class CurrencyFormatter {
  CurrencyFormatter._();

  static const symbol = '₱';

  /// Accepts up to 9 peso digits (₱999,999,999.99) and up to 2 decimals.
  static final _pattern = RegExp(r'^(\d{1,9})(?:\.(\d{0,2}))?$');
  static final _ignored = RegExp(r'[\s,₱]');

  /// `50000` -> `₱500.00`, `117000` -> `₱1,170.00`.
  static String format(int centavos, {bool withSymbol = true}) {
    final negative = centavos < 0;
    final abs = centavos.abs();
    final pesos = _group(abs ~/ 100);
    final cents = (abs % 100).toString().padLeft(2, '0');
    return '${negative ? '-' : ''}${withSymbol ? symbol : ''}$pesos.$cents';
  }

  /// Plain number for CSV / Excel: `105000` -> `1050.00`.
  static String plain(int centavos) =>
      format(centavos, withSymbol: false).replaceAll(',', '');

  /// For PDF output, whose built-in font has no ₱ glyph: `PHP 1,050.00`.
  static String pdf(int centavos) =>
      'PHP ${format(centavos, withSymbol: false)}';

  /// Text to prefill an input field when editing: `50000` -> `500`,
  /// `4950` -> `49.50`.
  static String toInputText(int centavos) =>
      centavos % 100 == 0 ? (centavos ~/ 100).toString() : plain(centavos);

  /// Parses user input into centavos. Returns null for invalid or negative
  /// input. Accepts `500`, `500.5`, `1,050.00`, `₱ 40`.
  static int? parse(String input) {
    final cleaned = input.replaceAll(_ignored, '');
    final match = _pattern.firstMatch(cleaned);
    if (match == null) return null;
    final pesos = int.parse(match.group(1)!);
    final fraction = (match.group(2) ?? '').padRight(2, '0');
    return pesos * 100 + int.parse(fraction);
  }

  static String _group(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}
