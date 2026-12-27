import 'support/curved_regressions.dart';
import 'support/dash_resize_regressions.dart';
import 'support/fill_regressions.dart';
import 'support/path_offset_regressions.dart';
import 'support/round_dash_regressions.dart';
import 'support/side_end_regressions.dart';
import 'support/transition_regressions.dart';

Future<void> checkLibrary() async {
  // The helpers throw on any mismatch. Also fail if a group stops exercising its cases.
  final results = {
    'fill': await checkFillRegressions(),
    'side fill': await checkSideFillRegressions(),
    'offset': await checkPathOffsetRegressions(),
    'transition': await checkTransitionRegressions(),
    'biarc': checkBiarcTween(),
    'curves': await checkCurvedRegressions(),
    'round dash': await checkRoundDashRegressions(),
    'dash resize': await checkDashResizeRegressions(),
    'side ends': await checkSideEnds(),
  };
  for (final result in results.entries) {
    if (result.value <= 0) throw StateError('No cases for ${result.key}');
  }
}
