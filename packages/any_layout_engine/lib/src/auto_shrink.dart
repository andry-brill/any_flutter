part of 'solver.dart';

/// Redistribute only the auto peers' combined CSS allocation under shortage.
void _shareAutoBudget(List<_Item> peers) {
  if (peers.length < 2) return;
  final budget = _sum(peers.map((i) => i.target));
  if (budget >= _sum(peers.map((i) => i.hypothetical))) return;
  _shareByWeight(peers, budget, (i) => i.hypothetical);
}

void _resolveAutoLine(_FlexPass pass, List<_Item> items, double budget) {
  final active = items.toList();
  final peers = items.where((i) => i.autoShrink).toList();
  final declared = peers.where((i) => i.flex.adaptive != null).toList();
  double expandedFloor(_Item i) => math.max(i.minimum, i.flex.adaptive!.threshold);
  double compactSize(_Item i) => i.flex.adaptive!.compact.clamp(i.minimum, i.maximum);
  void hold(_Item i, double extent) {
    i.target = extent;
    budget -= extent;
    active.remove(i);
    peers.remove(i);
  }

  void compact(_Item i) {
    hold(i, compactSize(i));
    declared.remove(i);
    i.frame = pass.child(i, limit: i.target, tight: true, crossTight: pass.fixedCross(i));
  }

  if (declared.isNotEmpty) {
    for (final i in declared.where((i) => i.maximum < i.flex.adaptive!.threshold).toList()) {
      compact(i);
    }
    var required = 0.0;
    for (final i in active) {
      required += i.autoShrink && i.flex.adaptive != null
          ? expandedFloor(i)
          : i.flex.shrink == 0
          ? i.hypothetical
          : i.minimum;
    }
    var shortage = required - budget;
    while (shortage > 1e-9 && declared.isNotEmpty) {
      _Item? candidate;
      var saving = 0.0;
      // Prefer a single switch that suffices, preserving the earlier control
      // on a tie. Otherwise make the largest useful reduction and retry.
      for (final i in declared.reversed) {
        final reduction = expandedFloor(i) - compactSize(i);
        if (reduction > saving) {
          candidate = i;
          saving = reduction;
          if (saving >= shortage) break;
        }
      }
      if (candidate == null) break;
      compact(candidate);
      shortage -= saving;
    }
    for (final i in declared) {
      i.minimum = expandedFloor(i);
    }
  }

  while (active.isNotEmpty) {
    _flexLengths(active, budget);
    _shareAutoBudget(peers);
    _Item? released;
    for (final i in peers.reversed) {
      // At its floor a peer cannot release any space. Wait for other
      // releases before laying it out, since its target may still grow.
      if (!i.flex.looseAllocation || i.target == i.minimum) continue;
      if (i.frame != null && pass.length(i.frame!) == i.target) continue;
      i.frame = pass.child(i, limit: i.target, minimum: i.minimum, crossTight: pass.fixedCross(i));
      if (pass.length(i.frame!) + 1e-8 < i.target) {
        released = i;
        break;
      }
    }
    if (released == null) break;
    // Keep this offer's actual frame. All other children can reclaim space,
    // including a numeric sibling clamped to its minimum in the last pass.
    hold(released, pass.length(released.frame!));
  }
}
