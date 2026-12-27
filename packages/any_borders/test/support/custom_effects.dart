import 'dart:ui';

import 'package:any_borders/any_borders.dart';

/// Public-only test providers record the actual contacts used during painting.
class RecordingEnd extends SideEnd {
  final List<SideFrame> frames;
  const RecordingEnd(this.frames, {required super.trim});

  @override
  RecordingEnd copyWith({double? trim}) =>
      RecordingEnd(frames, trim: trim ?? this.trim);

  @override
  List<CornerSegment> buildSegments(SideFrame frame) {
    frames.add(frame);
    final bend = CornerSegment(
        frame.outer, frame.at(2, -2), frame.at(-2, 2), frame.inner);
    final (a, b) = bend.split(.5);
    return [a, b];
  }
}

class IncompleteEnd extends RecordingEnd {
  IncompleteEnd() : super([], trim: 7);
  @override
  List<CornerSegment> buildSegments(SideFrame frame) =>
      [CornerSegment.line(frame.outer, frame.center)];
}

class CircleMarker extends Marker {
  final double radius;
  const CircleMarker(this.radius, {super.fill});

  @override
  Path buildPath(SideFrame frame) =>
      Path()..addOval(Rect.fromCircle(center: frame.center, radius: radius));
}

class RecordingCircle extends CircleMarker {
  final List<SideFrame> frames;
  const RecordingCircle(this.frames) : super(2);
  @override
  Path buildPath(SideFrame frame) {
    frames.add(frame);
    return super.buildPath(frame);
  }
}

class RecordingRect extends Marker {
  final List<SideFrame> frames;
  final Size size;
  const RecordingRect(this.frames, this.size, {super.overhang});
  @override
  Path buildPath(SideFrame frame) {
    frames.add(frame);
    return Path()
      ..addRect(Rect.fromCenter(
          center: frame.center, width: size.width, height: size.height));
  }
}
