import 'package:delivery_track/utils/currency_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('format', () {
    test('formats centavos as pesos with grouping', () {
      expect(CurrencyFormatter.format(0), '₱0.00');
      expect(CurrencyFormatter.format(5000), '₱50.00');
      expect(CurrencyFormatter.format(50000), '₱500.00');
      expect(CurrencyFormatter.format(117000), '₱1,170.00');
      expect(CurrencyFormatter.format(123456789), '₱1,234,567.89');
      expect(CurrencyFormatter.format(-5050), '-₱50.50');
    });

    test('plain, pdf and input text variants', () {
      expect(CurrencyFormatter.plain(105000), '1050.00');
      expect(CurrencyFormatter.pdf(105000), 'PHP 1,050.00');
      expect(CurrencyFormatter.toInputText(50000), '500');
      expect(CurrencyFormatter.toInputText(4950), '49.50');
    });
  });

  group('parse', () {
    test('accepts common inputs', () {
      expect(CurrencyFormatter.parse('500'), 50000);
      expect(CurrencyFormatter.parse('500.5'), 50050);
      expect(CurrencyFormatter.parse('500.50'), 50050);
      expect(CurrencyFormatter.parse('1,050'), 105000);
      expect(CurrencyFormatter.parse('₱ 40'), 4000);
      expect(CurrencyFormatter.parse('0'), 0);
      expect(CurrencyFormatter.parse(' 30 '), 3000);
    });

    test('rejects invalid inputs', () {
      expect(CurrencyFormatter.parse(''), isNull);
      expect(CurrencyFormatter.parse('abc'), isNull);
      expect(CurrencyFormatter.parse('1.234'), isNull);
      expect(CurrencyFormatter.parse('-5'), isNull);
      expect(CurrencyFormatter.parse('1.2.3'), isNull);
      expect(CurrencyFormatter.parse('1234567890'), isNull);
    });

    test('round-trips through input text', () {
      for (final c in [0, 1, 99, 100, 4950, 50000, 99999999999]) {
        expect(CurrencyFormatter.parse(CurrencyFormatter.toInputText(c)), c);
      }
    });
  });
}
