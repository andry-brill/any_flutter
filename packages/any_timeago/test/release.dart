import 'package:any_timeago/any_timeago.dart';
import 'package:any_timeago/locales/en.dart' as en;
import 'package:any_timeago/locales/fr.dart' as fr;

void checkLibrary() {
  for (final (milliseconds, locale, expected) in [
    (29999, en.locale, 'just now'),
    (30000, en.locale, '1 minute ago'),
    (-30000, en.locale, 'in 1 minute'),
    (120000, en.locale, '2 minutes ago'),
    (60000, fr.locale, 'il y a 1 minute'),
    (-120000, fr.locale, 'dans 2 minutes'),
  ]) {
    final actual = durationAgo(Duration(milliseconds: milliseconds), locale: locale);
    if (actual != expected) throw StateError('$milliseconds ms: expected "$expected", got "$actual"');
  }
}
