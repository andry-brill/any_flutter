import 'dart:ui';

import 'package:any_borders/any_borders.dart';

/// Public-only test providers record the actual contacts used during painting.
class RecordingEnd extends AnySideEnd {
  final List<AnySideFrame> frames;
  const RecordingEnd(this.frames, {required super.trim});

  @override
  RecordingEnd copyWith({double? trim}) =>
      RecordingEnd(frames, trim: trim ?? this.trim);

  @override
  List<AnyCornerSegment> buildSegments(AnySideFrame frame) {
    frames.add(frame);
    final bend = AnyCornerSegment(
        frame.outer, frame.at(2, -2), frame.at(-2, 2), frame.inner);
    final (a, b) = bend.split(.5);
    return [a, b];
  }
}

class IncompleteEnd extends RecordingEnd {
  IncompleteEnd() : super([], trim: 7);
  @override
  List<AnyCornerSegment> buildSegments(AnySideFrame frame) =>
      [AnyCornerSegment.line(frame.outer, frame.center)];
}

class CircleMarker extends AnyMarker {
  final double radius;
  const CircleMarker(this.radius, {super.fill});

  @override
  Path buildPath(AnySideFrame frame) =>
      Path()..addOval(Rect.fromCircle(center: frame.center, radius: radius));
}

class RecordingCircle extends CircleMarker {
  final List<AnySideFrame> frames;
  const RecordingCircle(this.frames) : super(2);
  @override
  Path buildPath(AnySideFrame frame) {
    frames.add(frame);
    return super.buildPath(frame);
  }
}

class RecordingRect extends AnyMarker {
  final List<AnySideFrame> frames;
  final Size size;
  const RecordingRect(this.frames, this.size, {super.overhang});
  @override
  Path buildPath(AnySideFrame frame) {
    frames.add(frame);
    return Path()
      ..addRect(Rect.fromCenter(
          center: frame.center, width: size.width, height: size.height));
  }
}
