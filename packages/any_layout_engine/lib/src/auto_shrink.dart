part of 'solver.dart';

/// Redistribute only the auto peers' combined CSS allocation under shortage.
/// Each peer takes clamp(level * weight, minimum, preferred).
void _shareAutoBudget(List<_Item> peers) {
  if (peers.length < 2) return;
  var budget = _sum(peers.map((i) => i.target));
  if (budget >= _sum(peers.map((i) => i.hypothetical))) return;
  final remaining = peers.toList();
  while (remaining.isNotEmpty) {
    // Normalize again after each freeze so that even very different finite
    // weights can claim the budget left by a peer at its preferred size.
    final largest = remaining.fold(0.0, (w, i) => math.max(w, i.flex.weight));
    final total = _sum(remaining.map((i) => i.flex.weight / largest));
    var allocated = 0.0;
    for (final i in remaining) {
      final share = budget * ((i.flex.weight / largest) / total);
      i.target = share.clamp(i.minimum, i.hypothetical);
      allocated += i.target;
    }
    if ((allocated - budget).abs() <= 1e-9) return;
    final freezeMinima = allocated > budget;
    final previousCount = remaining.length;
    remaining.removeWhere((i) {
      if (i.target != (freezeMinima ? i.minimum : i.hypothetical)) return false;
      budget -= i.target;
      return true;
    });
    if (remaining.length == previousCount) return; // Only rounding error remains.
  }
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
      if (!i.flex.looseAllocation) continue;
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
