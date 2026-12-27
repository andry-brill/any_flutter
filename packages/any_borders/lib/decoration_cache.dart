import 'dart:collection';
import 'dart:ui';

import 'contour.dart';

typedef DecorationCacheKey = (Decoration, Size, TextDirection?);

/// Small shared cache for contours.
class DecorationCache {
  static int limit = 1000;

  static final LinkedHashMap<DecorationCacheKey, List<Contour>> _contours =
      LinkedHashMap<DecorationCacheKey, List<Contour>>();

  // The last successful lookup already occupies the most recent LRU slot.
  // Identical decorations can repaint without repeatedly hashing every side.
  static DecorationCacheKey? _recent;
  static List<Contour>? _value;
  static List<Contour>? get(DecorationCacheKey key) {
    final recent = _recent;
    if (recent != null &&
        identical(recent.$1, key.$1) &&
        recent.$2 == key.$2 &&
        recent.$3 == key.$3) {
      return _value;
    }
    final contour = _contours[key];
    if (contour == null) return null;

    _contours.remove(key);
    _contours[key] = contour;
    _recent = key;
    _value = contour;
    return contour;
  }

  static void put(DecorationCacheKey key, List<Contour> contours) {
    _recent = null;
    _value = null;
    _contours.remove(key);
    _contours[key] = List<Contour>.unmodifiable(contours);

    while (_contours.length > limit) {
      _contours.remove(_contours.keys.first);
    }
  }

  static void clear() {
    _recent = null;
    _value = null;
    _contours.clear();
  }
}
