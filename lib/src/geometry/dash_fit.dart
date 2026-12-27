part of 'core.dart';

// Distances stay on the measured source contour. The same scale applies to
// every selected length. Reserved corners can grow but cannot be shortened.
class _DashFit {
  final int count;
  final double dashScale, gapScale, cornerScale, error;

  const _DashFit(
      this.count, this.dashScale, this.gapScale, this.cornerScale, this.error);
}

typedef _DashSink = void Function(double start, double end);
typedef _DashCandidate = void Function(
    int count, double painted, double gaps, double shortest);

/// One continuous run, an authored side, or the span between two corner
/// reservations. Odd patterns repeat twice so each entry plays both roles.
sealed class _DashLayout {
  final AnyDash dash;
  final double length, capWidth;
  final List<double> pattern;
  final bool resizeDashes, resizeGaps, resizeCorners;
  late final int pairs;
  late final double ink, space, cycle, minGap;

  _DashLayout(this.dash, this.length, double width,
      {this.resizeCorners = false})
      : pattern = dash.pattern,
        capWidth = dash.cap == AnyDashCap.round ? width : 0,
        resizeDashes = dash.resizing.contains(DashResize.dashes),
        resizeGaps = dash.resizing.contains(DashResize.gaps) {
    pairs = pattern.length.isOdd ? pattern.length : pattern.length ~/ 2;
    double painted = 0, gaps = 0, shortest = double.infinity;
    for (int i = 0; i < pairs; i++) {
      painted += _dash(i);
      final gap = _gap(i);
      gaps += gap;
      shortest = math.min(shortest, gap);
    }
    ink = painted;
    space = gaps;
    minGap = shortest;
    cycle = ink + space;
    if (!cycle.isFinite || length / cycle > 1000000) {
      throw ArgumentError('Dash cycle is outside the supported range.');
    }
  }

  double _dash(int i) => pattern[(2 * i) % pattern.length];
  double _gap(int i) => pattern[(2 * i + 1) % pattern.length];

  void emit(double startTurn, double endTurn, _DashSink paint);
  void _candidates(double room, _DashCandidate consider);

  // Compare the two counts bracketing the requested length. Prefer the
  // smaller proportional change, discarding impossible or hidden gaps.
  _DashFit? _fitPattern(double corners) {
    final room = length - corners;
    if (room <= capWidth) return null;
    _DashFit? best;
    void consider(int count, double painted, double gaps, double shortest) {
      final difference = room - (painted + gaps);
      // A few ulps of arc-length error must not cost a whole repetition
      // when corners are the only flexible part.
      final delta = difference.abs() < length * 1e-12 ? 0.0 : difference;
      final growEnds = resizeCorners && delta > 0;
      final adjustable = (resizeDashes ? painted : 0.0) +
          (resizeGaps ? gaps : 0.0) +
          (growEnds ? corners : 0.0);
      if (adjustable == 0 && delta != 0) return;
      final change = delta == 0 ? 0.0 : delta / adjustable;
      final scale = 1 + change;
      if (!scale.isFinite ||
          scale <= 0 ||
          (best != null && change.abs() >= best!.error)) {
        return;
      }
      if (resizeGaps && scale < 1 && shortest * scale <= capWidth) return;
      best = _DashFit(count, resizeDashes ? scale : 1, resizeGaps ? scale : 1,
          growEnds ? scale : 1, change.abs());
    }

    _candidates(room, consider);
    return best;
  }
}

/// Continuous runs and per-side restarts use complete periodic cycles.
final class _PeriodicDashLayout extends _DashLayout {
  _PeriodicDashLayout(super.dash, super.length, super.width);

  @override
  void _candidates(double room, _DashCandidate consider) {
    final n = (room / cycle).floor();
    for (int i = math.max(n, 1); i <= n + 1; i++) {
      consider(i, i * ink, i * space, minGap);
    }
  }

  @override
  void emit(double startTurn, double endTurn, _DashSink paint) {
    if (!resizeDashes && !resizeGaps) {
      _periodic(null, paint);
      return;
    }
    final fit = _fitPattern(0);
    if (fit == null) {
      paint(0, length);
    } else {
      _periodic(fit, paint);
    }
  }

  // A full turn of the original phase still advances exactly one fitted
  // repeat. Compute each origin independently to avoid drift at the seam.
  void _periodic(_DashFit? fit, _DashSink paint) {
    final period = fit == null ? cycle : length / fit.count;
    final dashScale = fit?.dashScale ?? 1, gapScale = fit?.gapScale ?? 1;
    final offset = dash.phase % cycle;
    final phase = fit == null ? offset : offset / cycle * period;
    final count = (fit?.count ?? (length / cycle).ceil()) + (phase > 0 ? 1 : 0);
    for (int n = 0; n < count; n++) {
      var pos = n * period - phase;
      if (pos >= length) return;
      for (int i = 0; i < pairs; i++) {
        final end = pos + _dash(i) * dashScale;
        if (end <= pos) {
          throw ArgumentError(
              'Dash resolution is below floating-point precision.');
        }
        if (end > 0) paint(math.max(0.0, pos), math.min(length, end));
        pos = end + _gap(i) * gapScale;
        if (pos >= length) return;
      }
    }
  }
}

/// Each end contributes a reserved portion of the corner dash.
final class _CornerDashLayout extends _DashLayout {
  _CornerDashLayout(AnyDash dash, double length, double width)
      : super(dash, length, width,
            resizeCorners: dash.resizing.contains(DashResize.corners));

  @override
  void _candidates(double room, _DashCandidate consider) {
    // The two ends supply the first dash. The middle starts and ends
    // with a gap, and can finish partway through a multi-entry pattern.
    final firstGap = _gap(0);
    final cycles = math.max(0, ((room - firstGap) / cycle).floor());
    int count = cycles * pairs;
    double painted = cycles * ink, gaps = firstGap + cycles * space;
    double shortest = cycles == 0 ? firstGap : minGap;
    while (painted + gaps < room) {
      final nextPaint = painted + _dash(count + 1);
      final gap = _gap(count + 1);
      final nextGaps = gaps + gap;
      if (nextPaint + nextGaps <= painted + gaps) {
        throw ArgumentError(
            'Dash resolution is below floating-point precision.');
      }
      if (nextPaint + nextGaps >= room) {
        consider(count, painted, gaps, shortest);
      }
      count++;
      painted = nextPaint;
      gaps = nextGaps;
      shortest = math.min(shortest, gap);
    }
    consider(count, painted, gaps, shortest);
  }

  @override
  void emit(double startTurn, double endTurn, _DashSink paint) {
    final half = pattern.first / 2;
    final solid = dash.flow == AnyDashFlow.solidCorners;
    final start = solid ? math.max(half, startTurn) : half;
    final end = solid ? math.max(half, endTurn) : half;
    final fit = _fitPattern(start + end);
    if (fit == null) {
      paint(0, length);
    } else {
      // For corner-only fitting, center the unchanged interior pattern
      // between the two turns even if their radii differ.
      final onlyEnds = !resizeDashes && !resizeGaps;
      final extra = (fit.cornerScale - 1) * (start + end) / 2;
      final lead = onlyEnds ? start + extra : start * fit.cornerScale;
      final tail = onlyEnds ? end + extra : end * fit.cornerScale;
      paint(0, lead);
      var pos = lead + _gap(0) * fit.gapScale;
      for (int i = 1; i <= fit.count; i++) {
        final finish = pos + _dash(i) * fit.dashScale;
        paint(pos, finish);
        pos = finish + _gap(i) * fit.gapScale;
      }
      paint(length - tail, length);
    }
  }
}
