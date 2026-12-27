import 'dart:collection';
import 'dart:ui';

import 'any_contour.dart';

typedef AnyDecorationCacheKey = (AnyDecoration, Size, TextDirection?);

/// Small shared cache for contours.
class AnyDecorationCache {
  static int limit = 1000;

  static final LinkedHashMap<AnyDecorationCacheKey, List<AnyContour>>
      _contours = LinkedHashMap<AnyDecorationCacheKey, List<AnyContour>>();

  // The last successful lookup already occupies the most recent LRU slot.
  // Identical decorations can repaint without repeatedly hashing every side.
  static AnyDecorationCacheKey? _recent;
  static List<AnyContour>? _value;
  static List<AnyContour>? get(AnyDecorationCacheKey key) {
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

  static void put(AnyDecorationCacheKey key, List<AnyContour> contours) {
    _recent = null;
    _value = null;
    _contours.remove(key);
    _contours[key] = List<AnyContour>.unmodifiable(contours);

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
