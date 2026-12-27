/// Checks a caller-supplied layout extent even when assertions are disabled.
void checkExtent(double value, String name, {bool positive = false}) {
  if (!value.isFinite || (positive ? value <= 0 : value < 0)) {
    throw ArgumentError.value(value, name);
  }
}

/// Resolve spacing before it can affect wrapping, track sizes or placement.
double resolveGap(double value, String name) {
  if (!value.isFinite) throw ArgumentError.value(value, name);
  assert(value >= 0, '$name must be nonnegative.');
  return value < 0 ? 0 : value;
}
