import 'edge_profile.dart';

/// Edge profiles for BoxDecoration, with the same fallback order as sides.
/// Null inherits; [StraightProfile] explicitly disables an inherited profile.
class BoxBorderProfiles {
  final EdgeProfile all;
  final EdgeProfile? horizontal;
  final EdgeProfile? vertical;
  final EdgeProfile? top;
  final EdgeProfile? right;
  final EdgeProfile? bottom;
  final EdgeProfile? left;

  const BoxBorderProfiles({
    this.all = const StraightProfile(),
    this.horizontal,
    this.vertical,
    this.top,
    this.right,
    this.bottom,
    this.left,
  });

  /// Profiles in top, right, bottom, left construction order.
  List<EdgeProfile> get resolvedProfiles => List.unmodifiable([
        top ?? horizontal ?? all,
        right ?? vertical ?? all,
        bottom ?? horizontal ?? all,
        left ?? vertical ?? all,
      ]);

  @override
  bool operator ==(Object other) =>
      other is BoxBorderProfiles &&
      other.all == all &&
      other.horizontal == horizontal &&
      other.vertical == vertical &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom &&
      other.left == left;

  @override
  int get hashCode =>
      Object.hash(all, horizontal, vertical, top, right, bottom, left);
}
