part of 'solver.dart';

class _Item {
  _Item(
    this.id,
    this.style,
    this.marginMainStart,
    this.marginMainEnd,
    this.marginCrossStart,
    this.marginCrossEnd,
    this.autoStart,
    this.autoEnd,
    this.autoCrossStart,
    this.autoCrossEnd,
  );
  final Object id;
  final NodeStyle style;
  FlexChild get flex => style.flex;
  bool get autoShrink => flex.shrink == FlexShrink.auto;
  final double marginMainStart, marginMainEnd, marginCrossStart, marginCrossEnd;
  final bool autoStart, autoEnd, autoCrossStart, autoCrossEnd;
  double get margins => marginMainStart + marginMainEnd;
  double basis = 0, minimum = 0, maximum = double.infinity, target = 0, gap = 0, innerInset = 0;
  bool needsBasis = false, frozen = false;
  double? specified;
  double? measuredCross;
  _Frame? frame;
  double get hypothetical => basis.clamp(minimum, maximum);
}

class _Line {
  final items = <_Item>[];
  List<_Item>? remaining;
  bool grows = false;
  double cross = 0, ascent = 0, occupied = 0;
}

// Each peer takes clamp(level * weight, minimum, cap). Redistribute any
// excess or shortfall among the peers that have room to adjust.
void _shareByWeight(List<_Item> peers, double budget, double Function(_Item) cap) {
  if (peers.length == 1 || budget.isInfinite) {
    for (final i in peers) {
      i.target = budget.clamp(i.minimum, cap(i));
    }
    return;
  }
  final remaining = peers.toList();
  while (remaining.isNotEmpty) {
    // Normalize again after each freeze so that even very different finite
    // weights can claim the budget left by a peer at its upper bound.
    final largest = remaining.fold(0.0, (w, i) => math.max(w, i.flex.weight));
    final total = _sum(remaining.map((i) => i.flex.weight / largest));
    var allocated = 0.0;
    for (final i in remaining) {
      final share = budget * ((i.flex.weight / largest) / total);
      i.target = share.clamp(i.minimum, cap(i));
      allocated += i.target;
    }
    if ((allocated - budget).abs() <= 1e-9) return;
    final freezeMinima = allocated > budget;
    final previousCount = remaining.length;
    remaining.removeWhere((i) {
      if (i.target != (freezeMinima ? i.minimum : cap(i))) return false;
      budget -= i.target;
      return true;
    });
    if (remaining.length == previousCount) return; // Only rounding error remains.
  }
}

class _FlexPass {
  _FlexPass(this.solver, this.style, this.input);
  final _Solver solver;
  final FlexStyle style;
  final LayoutInput input;
  List<_Item>? _pending;
  bool hasRemaining = false;
  bool get row => style.axis == LayoutAxis.horizontal;
  AxisOffer get main => row ? input.x : input.y;
  AxisOffer get cross => row ? input.y : input.x;
  bool get flipMain => style.reverse != (row && style.direction == FlowDirection.rtl);
  bool get flipCross => (style.wrap == Wrapping.reverse) != (!row && style.direction == FlowDirection.rtl);
  double length(_Frame f) => row ? f.w : f.h;
  double breadth(_Frame f) => row ? f.h : f.w;
  double allocated(_Item i) => i.frame == null ? i.target : length(i.frame!);
  AlignmentMode alignment(_Item item) => item.flex.align ?? style.align;
  bool stretch(_Item item) =>
      alignment(item) == AlignmentMode.stretch &&
      (row ? item.style.height : item.style.width).resolve(cross.exact) == null &&
      !item.autoCrossStart &&
      !item.autoCrossEnd;

  LayoutInput childInput(
    _Item i, {
    required double limit,
    required bool tight,
    double minimum = 0,
    double? crossTight,
    IntrinsicSize? intrinsic,
    required QueryKind query,
  }) {
    final mainOffer = AxisOffer(
      min: tight ? limit : minimum,
      max: limit,
      basis: main.exact,
      intrinsic: intrinsic ?? main.intrinsic,
    );
    final crossOffer = AxisOffer(
      min: crossTight ?? 0,
      max: crossTight ?? _nonneg(cross.max - i.marginCrossStart - i.marginCrossEnd),
      basis: cross.exact,
      intrinsic: cross.intrinsic,
    );
    return LayoutInput(
      x: row ? mainOffer : crossOffer,
      y: row ? crossOffer : mainOffer,
      query: query,
      baseline: input.baseline ?? (alignment(i) == AlignmentMode.baseline ? BaselineKind.alphabetic : null),
    );
  }

  _Frame child(
    _Item i, {
    double limit = double.infinity,
    bool tight = false,
    double minimum = 0,
    double? crossTight,
    bool naturalFlex = false,
  }) {
    return solver.solve(
      i.id,
      childInput(i, limit: limit, tight: tight, minimum: minimum, crossTight: crossTight, query: input.query),
      style.direction,
      naturalFlex: naturalFlex,
    );
  }

  double preferred(
    _Item i,
    LayoutAxis axis, {
    double limit = double.infinity,
    bool tight = false,
    double? crossTight,
    bool contentMinimum = false,
  }) {
    final offer = childInput(
      i,
      limit: limit,
      tight: tight,
      crossTight: crossTight,
      intrinsic: contentMinimum ? IntrinsicSize.minContent : null,
      query: contentMinimum ? QueryKind.dry : input.query,
    );
    return solver.extent(i.id, offer, style.direction, axis, ignorePreferredAxis: contentMinimum ? style.axis : null);
  }

  double basis(_Item i, {double limit = double.infinity}) {
    final natural = main.max.isInfinite && !i.autoShrink && i.flex.grow == 0;
    // A positive minimum doesn't necessarily cause growth. Keep an unbounded
    // natural layout until the line tells us whether its target changed.
    final shrinkWrapped =
        style.wrap == Wrapping.none &&
        (main.max.isInfinite ? main.min == 0 || hasRemaining : main.min == 0 && i.autoShrink);
    final loose = i.autoShrink && i.flex.looseAllocation;
    final reusable = natural || loose || shrinkWrapped;
    final container = solver.host.containerStyle(i.id);
    final fixed = fixedCross(i);
    // A parallel line with independent dimensions can keep its natural
    // layout. Relative sizes and stretch may depend on the final allocation.
    if (!loose && container != null) {
      final independent =
          container is FlexStyle &&
          container.axis == style.axis &&
          container.wrap == Wrapping.none &&
          i.style.aspectRatio == null &&
          !i.style.width.fraction &&
          !i.style.height.fraction;
      if (!reusable || input.preferredAxis != null || !independent) {
        return preferred(i, style.axis, limit: limit, crossTight: fixed);
      }
    }
    final frame = child(i, limit: limit, crossTight: fixed, naturalFlex: !loose && container != null);
    final extent = length(frame);
    if (reusable && frame.offer.preferredAxis == null && extent >= i.minimum && extent <= i.maximum) {
      i.frame = frame;
    }
    return extent;
  }

  double stretched(_Item i, double available) {
    final b = i.style;
    final p = _sides(b.padding, input.x.exact, style.direction),
        border = _sides(b.border, input.x.exact, style.direction);
    final inset = row ? p.top + p.bottom + border.top + border.bottom : p.left + p.right + border.left + border.right;
    double? bound(Dimension d) {
      final n = d.resolve(cross.exact);
      return n == null ? null : math.max(inset, n + (b.sizing == BoxSizing.contentBox ? inset : 0));
    }

    final min = bound(row ? b.minHeight : b.minWidth) ?? inset;
    final max = bound(row ? b.maxHeight : b.maxWidth) ?? double.infinity;
    return available.clamp(min, math.max(min, max));
  }

  double? fixedCross(_Item i, {bool lineFull = false}) =>
      style.wrap == Wrapping.none && (cross.exact != null || lineFull) && stretch(i)
      ? stretched(i, cross.max - i.marginCrossStart - i.marginCrossEnd)
      : null;

  _Item item(Object id) {
    final ns = solver.host.style(id), e = ns.margin;
    final flex = ns.flex, adaptive = flex.adaptive, gap = flex.gapBefore;
    checkExtent(flex.grow, 'grow');
    if (flex.shrink != FlexShrink.auto) checkExtent(flex.shrink, 'shrink');
    checkExtent(flex.weight, 'weight', positive: true);
    if (adaptive != null &&
        !(adaptive.compact >= 0 &&
            adaptive.compact <= adaptive.threshold &&
            adaptive.threshold <= adaptive.expanded &&
            adaptive.expanded < double.infinity)) {
      throw ArgumentError('Expected finite extents with 0 <= compact <= threshold <= expanded.');
    }
    var (start, end) = row ? (e.start, e.end) : (e.top, e.bottom);
    var (before, after) = row ? (e.top, e.bottom) : (e.start, e.end);
    if (style.reverse) (start, end) = (end, start);
    if (style.wrap == Wrapping.reverse) (before, after) = (after, before);
    final basisWidth = input.x.exact;
    double edge(Dimension d) => d.resolve(basisWidth) ?? 0;
    final i = _Item(
      id,
      ns,
      edge(start),
      edge(end),
      edge(before),
      edge(after),
      start.value == null,
      end.value == null,
      before.value == null,
      after.value == null,
    );
    if (gap != null) i.gap = resolveGap(gap, 'gapBefore');
    final p = _sides(ns.padding, input.x.exact, style.direction),
        border = _sides(ns.border, input.x.exact, style.direction);
    i.innerInset = row ? p.left + p.right + border.left + border.right : p.top + p.bottom + border.top + border.bottom;
    double? resolve(Dimension d) {
      final value = d.resolve(main.exact);
      return value == null
          ? null
          : math.max(i.innerInset, value + (ns.sizing == BoxSizing.contentBox ? i.innerInset : 0));
    }

    i.minimum = resolve(row ? ns.minWidth : ns.minHeight) ?? i.innerInset;
    i.maximum = math.max(i.minimum, resolve(row ? ns.maxWidth : ns.maxHeight) ?? double.infinity);
    // Reserve only explicit bounds when choosing lines. The first measurement
    // must see the space left by the other items, even for a live-only child.
    if (flex.remainingMin != null) {
      hasRemaining = true;
      i.basis = i.minimum;
      return i;
    }
    i.specified = resolve(row ? ns.width : ns.height);
    final declared = resolve(flex.basis) ?? i.specified ?? (i.autoShrink ? adaptive?.expanded : null);
    if (declared != null) {
      i.basis = declared;
    } else if (i.autoShrink && main.max.isFinite) {
      (_pending ??= []).add(i);
    } else {
      // Collect the whole line's sizing policies before measuring any sibling.
      i.needsBasis = true;
    }
    return i;
  }

  double measureLine(List<_Item> items, double gap) {
    final pending = _pending;
    final reserve = pending != null && style.wrap == Wrapping.none;
    var natural = 0.0, available = main.max, seenContent = false;
    for (var index = 0; index < items.length; index++) {
      final i = items[index];
      if (i.needsBasis) i.basis = basis(i);
      if (i.flex.gapBefore == null) {
        i.gap = index == 0 ? 0 : gap;
      } else if (!seenContent || i.flex.isSpacer) {
        i.gap = 0;
      }
      seenContent |= !i.flex.isSpacer;
      if (reserve) {
        available -= i.margins + i.gap;
        // A numeric sibling that can still shrink must compete in the
        // allocation. Reserve its basis only when it cannot shrink.
        if (i.flex.remainingMin != null) {
          available -= i.minimum;
        } else if (!i.autoShrink && !i.flex.isSpacer) {
          if (i.flex.shrink != 0 && i.hypothetical > i.minimum) autoMinimum(i, true);
          if (i.flex.shrink == 0 || i.hypothetical == i.minimum) available -= i.hypothetical;
        }
      }
      natural += i.hypothetical + i.margins + i.gap;
    }
    if (pending != null) {
      for (final i in pending) {
        // With wrapping, siblings may end up on another line. Otherwise
        // every peer starts with the same space, regardless of child order.
        final limit = reserve ? available : main.max - i.margins;
        final before = i.hypothetical;
        i.basis = basis(i, limit: math.max(i.minimum, limit));
        natural += i.hypothetical - before;
      }
    }
    return natural;
  }

  void autoMinimum(_Item i, bool shortage) {
    if (i.flex.remainingMin != null) return;
    final box = i.style;
    if ((row ? box.minWidth : box.minHeight).resolve(main.exact) != null) return;
    if (i.flex.basis.resolve(main.exact) == null && !shortage) return;
    try {
      final declaredMinimum = i.autoShrink ? i.flex.adaptive?.compact : null;
      final minContent = declaredMinimum ?? preferred(i, style.axis, crossTight: fixedCross(i), contentMinimum: true);
      i.minimum = math.max(i.minimum, math.min(i.maximum, math.min(i.specified ?? double.infinity, minContent)));
    } on UnsupportedMeasurement {
      if (input.query == QueryKind.dry) rethrow;
    }
  }

  void allocateRemaining(_Line line, List<_Item> siblings, double minimum, double edges) {
    final peers = line.remaining!;
    var occupied = edges, lineFull = cross.exact != null;
    for (final i in siblings) {
      occupied += allocated(i);
      // On a single line a sibling can establish the final stretch size
      // even when the parent only supplied an upper bound.
      if (!lineFull && cross.max.isFinite && style.wrap == Wrapping.none) {
        lineFull = (i.measuredCross ?? breadth(i.frame!)) + i.marginCrossStart + i.marginCrossEnd >= cross.max;
      }
    }
    final low = _nonneg(minimum - occupied), high = _nonneg(main.max - occupied);
    _shareByWeight(peers, low, (i) => i.maximum);
    for (final i in peers) {
      i.minimum = i.target;
      if (i.flex.remainingMin == RemainingMin.fixed) i.maximum = i.target;
    }
    if (line.grows && high > low) _shareByWeight(peers, high, (i) => i.maximum);
    for (final i in peers) {
      i.frame = child(
        i,
        minimum: i.minimum,
        limit: i.target,
        crossTight: fixedCross(i, lineFull: lineFull),
      );
    }
  }

  // Finish stretch before sizing and justification. Only a growing remaining
  // item may change its main size in response to the final cross constraint.
  void finishLine(_Line line) {
    var occupied = 0.0;
    for (final i in line.items) {
      var f = i.frame;
      if (f == null || stretch(i)) {
        final size = stretched(i, _nonneg(line.cross - i.marginCrossStart - i.marginCrossEnd));
        if (f == null || breadth(f) != size) {
          final grow = i.flex.remainingMin == RemainingMin.grow;
          f = i.frame = child(
            i,
            minimum: i.minimum,
            limit: grow ? i.target : allocated(i),
            tight: !grow,
            // An unchanged cross size stays indefinite for percentage children.
            crossTight: i.measuredCross == size ? null : size,
          );
        }
      }
      occupied += length(f) + i.gap + i.margins;
    }
    line.occupied = occupied;
  }
}

// A definite allocation can resolve a percentage or bound an auto child's
// first offer even when the allocated length equals the natural length.
bool _needsAllocation(NodeStyle s, LayoutAxis axis) {
  if (s.flex.remainingMin == null && (s.flex.basis.fraction || s.flex.shrink == FlexShrink.auto)) return true;
  if (axis == LayoutAxis.vertical) return s.height.fraction || s.minHeight.fraction || s.maxHeight.fraction;
  bool relative(Edges e) => e.start.fraction || e.end.fraction || e.top.fraction || e.bottom.fraction;
  return s.width.fraction ||
      s.minWidth.fraction ||
      s.maxWidth.fraction ||
      relative(s.margin) ||
      relative(s.padding) ||
      relative(s.border);
}

_Frame _flex(
  _Solver solver,
  Object id,
  FlexStyle style,
  LayoutInput input,
  LayoutAxis? requestedAxis,
  bool naturalFlex,
) {
  final gap = resolveGap(style.gap, 'gap');
  final lineGap = resolveGap(style.lineGap, 'lineGap');
  final ids = solver.host.children(id);
  final row = style.axis == LayoutAxis.horizontal;
  final incoming = row ? input.x : input.y;
  if (style.expandMain && incoming.exact == null && incoming.max.isFinite && incoming.intrinsic == IntrinsicSize.none) {
    final filled = AxisOffer.tight(incoming.max, basis: incoming.max);
    input = LayoutInput(
      x: row ? filled : input.x,
      y: row ? input.y : filled,
      query: input.query,
      baseline: input.baseline,
      preferredAxis: input.preferredAxis,
    );
  }
  if (naturalFlex && ids.any((child) => _needsAllocation(solver.host.style(child), style.axis))) {
    requestedAxis = style.axis;
    input = LayoutInput(
      x: input.x,
      y: input.y,
      query: input.query,
      baseline: input.baseline,
      preferredAxis: requestedAxis,
    );
  }
  final pass = _FlexPass(solver, style, input), lines = <_Line>[];
  var line = _Line(), used = 0.0, hasContent = false;
  final candidates = ids.map(pass.item).toList();
  // A loose offer is an upper bound. In a shrink-wrapped line the actual
  // child sizes determine the extent, even for a preferred-size query.
  // Fixed shares only fill an existing minimum. Their explicit floors are
  // already in the basis, so a main-axis size query needn't lay them out.
  final shrinkWrap =
      pass.main.exact == null &&
      candidates.any(
        (i) => i.flex.remainingMin == null ? i.flex.looseAllocation : i.flex.remainingMin == RemainingMin.grow,
      );
  if (shrinkWrap && requestedAxis == style.axis) requestedAxis = null;
  var natural = pass.measureLine(candidates, gap);
  final shortage = natural > pass.main.max;
  for (final i in candidates) {
    final before = i.hypothetical;
    pass.autoMinimum(i, shortage);
    natural += i.hypothetical - before;
  }
  if (requestedAxis == style.axis && style.wrap == Wrapping.none) {
    final main = pass.main.constrain(natural);
    return _Frame(id, pass.row ? main : 0, pass.row ? 0 : main, input);
  }
  for (final i in candidates) {
    final extent = i.hypothetical + i.margins;
    if (!hasContent && i.flex.gapBefore != null) i.gap = 0;
    if (style.wrap != Wrapping.none &&
        line.items.isNotEmpty &&
        (pass.main.intrinsic == IntrinsicSize.minContent || used + i.gap + extent > pass.main.max)) {
      lines.add(line);
      line = _Line();
      used = 0;
      hasContent = false;
      i.gap = 0;
    }
    hasContent |= !i.flex.isSpacer;
    used += i.gap + extent;
    line.items.add(i);
    if (i.flex.remainingMin != null) {
      (line.remaining ??= []).add(i);
      line.grows |= i.flex.remainingMin == RemainingMin.grow;
    }
  }
  if (line.items.isNotEmpty) lines.add(line);
  final naturalMain = lines.fold(
    0.0,
    (largest, l) => math.max(largest, _sum(l.items.map((i) => i.hypothetical + i.gap + i.margins))),
  );
  var main = pass.main.constrain(naturalMain);
  if (requestedAxis == style.axis) return _Frame(id, pass.row ? main : 0, pass.row ? 0 : main, input);
  // A growing item can make a shrink-wrapped Flex wider or taller than
  // its initial bases. Size those lines first so other lines can distribute
  // that space to ordinary growers without laying them out twice.
  final sizeFromGrowth = shrinkWrap && lines.length > 1 && lines.any((l) => l.grows);
  final sizingOrder = sizeFromGrowth ? lines.where((l) => l.grows).followedBy(lines.where((l) => !l.grows)) : lines;
  final naturalLineCross = style.alignContent != AlignmentMode.stretch || pass.cross.min == 0;
  var grownMain = main;
  for (final l in sizingOrder) {
    final edges = _sum(l.items.map((i) => i.gap + i.margins));
    final remaining = l.remaining;
    final siblings = remaining == null ? l.items : l.items.where((i) => i.flex.remainingMin == null).toList();
    final budget =
        (l.grows ? main : grownMain) - edges - (remaining == null ? 0 : _sum(remaining.map((i) => i.minimum)));
    if (siblings.any((i) => i.autoShrink)) {
      _resolveAutoLine(pass, siblings, budget);
    } else {
      _flexLengths(siblings, budget);
    }
    for (final i in siblings) {
      if (i.frame != null && pass.length(i.frame!) == i.target) continue;
      final fixed = pass.fixedCross(i), tight = !i.flex.looseAllocation || i.autoShrink && i.target == i.minimum;
      // A stretched subtree may need a different cross size once its siblings
      // have been measured. Defer placement until the line size is known.
      if ((requestedAxis != null && (remaining == null || tight) && pass.alignment(i) != AlignmentMode.baseline) ||
          (tight && fixed == null && pass.stretch(i) && solver.host.containerStyle(i.id) is FlexStyle)) {
        i.frame = null;
        i.measuredCross = pass.preferred(
          i,
          pass.row ? LayoutAxis.vertical : LayoutAxis.horizontal,
          limit: i.target,
          tight: tight,
          crossTight: fixed,
        );
      } else {
        i.frame = pass.child(i, limit: i.target, tight: tight, crossTight: fixed);
      }
    }
    if (remaining != null) {
      pass.allocateRemaining(l, siblings, incoming.min, edges);
    }
    var descent = 0.0;
    for (final i in l.items) {
      final f = i.frame, c = i.measuredCross ?? pass.breadth(f!);
      l.cross = math.max(l.cross, c + i.marginCrossStart + i.marginCrossEnd);
      if (pass.row && pass.alignment(i) == AlignmentMode.baseline) {
        final baseline = pass.flipCross ? c - (f!.baseline ?? c) : f!.baseline ?? c;
        l.ascent = math.max(l.ascent, baseline + i.marginCrossStart);
        descent = math.max(descent, c - baseline + i.marginCrossEnd);
      }
    }
    l.cross = math.max(l.cross, l.ascent + descent);
    if (sizeFromGrowth && l.grows) {
      if (naturalLineCross && requestedAxis == null) {
        pass.finishLine(l);
      } else {
        l.occupied = _sum(l.items.map((i) => pass.allocated(i) + i.gap + i.margins));
      }
      grownMain = math.max(grownMain, pass.main.constrain(l.occupied));
    }
  }
  final naturalCross = _sum(lines.map((l) => l.cross)) + lineGap * math.max(0, lines.length - 1);
  final cross = pass.cross.constrain(naturalCross);
  if (requestedAxis != null) return _Frame(id, pass.row ? main : cross, pass.row ? cross : main, input);
  final spareCross = cross - naturalCross;
  for (final l in lines) {
    if (sizeFromGrowth && l.grows && naturalLineCross) continue;
    if (style.wrap == Wrapping.none) {
      l.cross = cross;
    } else if (style.alignContent == AlignmentMode.stretch && spareCross > 0) {
      l.cross += spareCross / lines.length;
    }
    pass.finishLine(l);
  }
  if (shrinkWrap) {
    main = pass.main.constrain(lines.fold(0.0, (largest, l) => math.max(largest, l.occupied)));
  }
  final lineSpacing = _spacing(style.alignContent, spareCross, lines.length);
  var linePos = lineSpacing.lead;
  for (final l in lines) {
    if (style.wrap == Wrapping.none) linePos = 0;
    final free = main - l.occupied;
    final autos = l.items.fold(0, (n, i) => n + (i.autoStart ? 1 : 0) + (i.autoEnd ? 1 : 0));
    final autoSpace = autos == 0 ? 0.0 : _nonneg(free) / autos;
    final spacing = _spacing(style.justify, autoSpace > 0 ? 0 : free, l.items.length);
    var cursor = spacing.lead;
    for (final i in l.items) {
      final avail = _nonneg(l.cross - i.marginCrossStart - i.marginCrossEnd);
      final f = i.frame!;
      final c = pass.breadth(f), m = pass.length(f), extra = avail - c;
      final double alignOffset;
      if (i.autoCrossStart || i.autoCrossEnd) {
        alignOffset = i.autoCrossStart ? _nonneg(extra) / (i.autoCrossEnd ? 2 : 1) : 0;
      } else if (pass.row && pass.alignment(i) == AlignmentMode.baseline) {
        final baseline = pass.flipCross ? c - (f.baseline ?? c) : f.baseline ?? c;
        alignOffset = l.ascent - baseline - i.marginCrossStart;
      } else {
        alignOffset = _spacing(pass.alignment(i), extra, 1).lead;
      }
      cursor += i.gap + i.marginMainStart + (i.autoStart ? autoSpace : 0);
      final mc = pass.flipMain ? main - cursor - m : cursor;
      final logicalCross = linePos + i.marginCrossStart + alignOffset;
      final cc = pass.flipCross ? cross - logicalCross - c : logicalCross;
      f.x = pass.row ? mc : cc;
      f.y = pass.row ? cc : mc;
      cursor += m + i.marginMainEnd + (i.autoEnd ? autoSpace : 0) + spacing.between;
    }
    linePos += l.cross + lineGap + lineSpacing.between;
  }
  final children = [
    for (final l in lines)
      for (final i in l.items) i.frame!,
  ];
  final baselineChild =
      lines.firstOrNull?.items
          .where((i) => pass.alignment(i) == AlignmentMode.baseline && i.frame?.baseline != null)
          .firstOrNull
          ?.frame ??
      children.where((f) => f.baseline != null).firstOrNull;
  return _Frame(
    id,
    pass.row ? main : cross,
    pass.row ? cross : main,
    input,
    children: children,
    baselineChild: baselineChild?.id,
    baseline: baselineChild?.baseline == null ? null : baselineChild!.y + baselineChild.baseline!,
  );
}

// CSS Flexbox §9.7. Freeze violations of the sign of the total violation.
void _flexLengths(List<_Item> items, double budget) {
  final natural = _sum(items.map((i) => i.hypothetical));
  if (budget == natural) {
    for (final i in items) {
      i.target = i.hypothetical;
    }
    return;
  }
  final grow = budget > natural;
  double factor(_Item i) => grow
      ? i.flex.grow
      : i.autoShrink
      ? 1
      : i.flex.shrink;
  for (final i in items) {
    i.frozen = factor(i) == 0 || (grow ? i.basis > i.hypothetical : i.basis < i.hypothetical);
    i.target = i.frozen ? i.hypothetical : i.basis;
  }
  final initial = budget - _sum(items.map((i) => i.target));
  while (true) {
    final active = items.where((i) => !i.frozen).toList();
    if (active.isEmpty) return;
    var free = budget - _sum(items.map((i) => i.frozen ? i.target : i.basis));
    final factors = _sum(active.map(factor));
    if (factors < 1 && (initial * factors).abs() < free.abs()) free = initial * factors;
    double innerBasis(_Item i) => grow ? 1 : _nonneg(i.basis - i.innerInset);
    final weights = [for (final i in active) factor(i) * innerBasis(i)];
    var total = _sum(weights);
    if (total.isInfinite) {
      // Finite numeric factors can still overflow when scaled by the basis.
      // Common divisors preserve the shares of both numeric and auto items.
      final largestFactor = active.fold(0.0, (v, i) => math.max(v, factor(i)));
      final largestBasis = active.fold(0.0, (v, i) => math.max(v, innerBasis(i)));
      for (var j = 0; j < active.length; j++) {
        weights[j] = (factor(active[j]) / largestFactor) * (innerBasis(active[j]) / largestBasis);
      }
      total = _sum(weights);
    }
    var violation = 0.0;
    final deltas = weights; // Reuse each slot once its share has been consumed.
    for (var j = 0; j < active.length; j++) {
      final i = active[j];
      final scaled = free * weights[j];
      final adjustment = total == 0
          ? 0.0
          : scaled.isInfinite
          ? free * (weights[j] / total)
          : scaled / total;
      final raw = i.basis + adjustment;
      i.target = raw.clamp(i.minimum, i.maximum);
      deltas[j] = i.target - raw;
      violation += deltas[j];
    }
    if (violation.abs() < 1e-9) return;
    for (var j = 0; j < active.length; j++) {
      if (deltas[j] * violation > 0) active[j].frozen = true;
    }
  }
}
