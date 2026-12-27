import 'api_extension_test.dart' as apiExtension;
import 'configurable_layout_test.dart' as configurableLayout;
import 'node_strategy_test.dart' as nodeStrategy;
import 'parent_header_layout_test.dart' as parentHeaderLayout;
import 'single_child_promotion_test.dart' as singleChildPromotion;
import 'visible_depth_layout_test.dart' as visibleDepthLayout;
import 'release_layout_test.dart' as releaseLayout;

void main() {
  apiExtension.registerIsolateTests();
  configurableLayout.registerIsolateTests();
  nodeStrategy.registerIsolateTests();
  parentHeaderLayout.registerIsolateTests();
  singleChildPromotion.registerIsolateTests();
  visibleDepthLayout.registerIsolateTests();
  releaseLayout.registerIsolateTests();
}
