import 'package:flutter_test/flutter_test.dart';

import 'alignment_joins_test.dart' as alignmentJoins;
import 'multi_paint_test.dart' as multiPaint;
import 'reported_examples_test.dart' as reportedExamples;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  alignmentJoins.registerGoldenTests();
  multiPaint.registerGoldenTests();
  reportedExamples.registerGoldenTests();
}
