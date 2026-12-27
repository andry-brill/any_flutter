import 'package:any_compact_format/any_compact_format.dart';
import 'package:any_compact_format/locales/en.dart' as en;
import 'package:any_compact_format/locales/uk.dart' as uk;

void checkLibrary() {
  final english = CompactFormatOptions(locale: en.locale, format: narrowNatural);
  final halfEven = CompactFormatOptions(
    locale: en.locale,
    format: narrowNatural,
    precision: const CompactPrecision.fraction(maximum: 1),
    rounding: CompactRounding.halfEven,
  );
  for (final (input, options, expected) in [
    ('999.5', english, '1k'),
    ('-1.25', halfEven, '-1.2'),
    ('1.25000000000000000001', halfEven, '1.3'),
    ('1234567', CompactFormatOptions(locale: uk.locale, format: localizedCompact), '1,23 млн'),
  ]) {
    final actual = compactFormat(Decimal.parse(input), options: options);
    if (actual != expected) throw StateError('$input: expected "$expected", got "$actual"');
  }

  try {
    compactFormat(1, options: const CompactFormatOptions(precision: CompactPrecision.significant(maximum: 0)));
  } on ArgumentError {
    return;
  }
  throw StateError('Invalid precision was accepted');
}
