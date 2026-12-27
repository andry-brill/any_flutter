/// Where to abbreviate a single line when it does not fit.
enum TextEllipsis {
  /// Keep the trailing graphemes.
  start,

  /// Keep both ends, preferring the leading side for an odd count.
  middle,

  /// Keep the leading graphemes. Ordinary text uses Flutter's end overflow.
  end,
}
