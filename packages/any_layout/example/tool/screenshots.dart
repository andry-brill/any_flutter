import 'package:any_layout/any_layout.dart' as layout;
import 'package:any_layout_example/demo_palette.dart';
import 'package:any_layout_example/main.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Widget> screenshots(BuildContext context, Widget Function(int, List<(String, Widget)>) gallery) {
  Widget toolbar(double width, {bool compacts = false}) => SizedBox(
    width: width,
    child: PhotoToolbar(compacts: compacts),
  );
  final unit = Theme.of(context).textTheme.bodyLarge!.fontSize!;
  Widget priorities(List<String> items) => SizedBox(width: 282, child: priorityGrid(items, unit, (_, _) {}, () {}));
  return {
    'screenshot': gallery(1, [('', _grid(icons: true))]),
    'overview': gallery(1, [
      ('Full labels', toolbar(696)),
      ('Middle ellipsis', toolbar(456)),
      ('Compact labels', toolbar(312, compacts: true)),
      ('Icons', toolbar(252, compacts: true)),
    ]),
    'overview_2': gallery(1, [
      ('Named grid areas', _grid(icons: false)),
      (
        'End-aligned categories',
        Theme(
          data: Theme.of(context)
              .copyWith(colorScheme: DemoColors.scheme, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (final expanded in [false, true])
                categoryWrap(expanded, unit, () {}, alignment: WrapAlignment.end, runAlignment: WrapAlignment.center),
            ],
          ),
        ),
      ),
      (
        'Reorder priorities',
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            priorities(['Rent', 'Savings', 'Travel']),
            const Icon(Icons.arrow_forward_rounded, color: DemoColors.blue, size: 34),
            priorities(['Travel', 'Rent', 'Savings']),
          ],
        ),
      ),
    ]),
  };
}

const _iconColors = [DemoColors.blue, DemoColors.blue, DemoColors.green, DemoColors.gray, DemoColors.green];

Widget _grid({required bool icons}) => layout.Grid(
  areas: CategoryGrid.areas,
  columns: CategoryGrid.columns,
  rows: CategoryGrid.rows,
  expandHeight: true,
  columnGap: icons ? 18 : CategoryGrid.gap,
  rowGap: icons ? 18 : CategoryGrid.gap,
  children: [
    for (final (i, item) in CategoryGrid.categories.indexed)
      layout.GridPlacement(
        area: item.name,
        child: DecoratedBox(
          decoration: BoxDecoration(color: item.fill, borderRadius: BorderRadius.circular(icons ? 30 : 12)),
          child: icons
              ? Icon(item.icon, size: 113, color: _iconColors[i])
              : Center(
                  child: Text(
                    item.name,
                    style: TextStyle(color: item.ink, fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                ),
        ),
      ),
  ],
);
