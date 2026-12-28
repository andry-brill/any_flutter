import 'dart:math' as math;

import 'package:any_layout/any_layout.dart' as layout;
import 'package:any_text/any_text.dart' as adaptive;
import 'package:material_ui/material_ui.dart';

import 'demo_palette.dart';

void main() => runApp(const LayoutExample());

/// Resize the preview or browser window to exercise all three layouts.
class LayoutExample extends StatelessWidget {
  const LayoutExample({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Account overview',
    theme: ThemeData(scaffoldBackgroundColor: DemoColors.canvas, colorScheme: DemoColors.scheme),
    home: const _Preview(),
  );
}

class _Preview extends StatefulWidget {
  const _Preview();
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  double fraction = 1;
  WrapAlignment alignment = WrapAlignment.end;
  WrapAlignment? overflowAlignment;
  WrapAlignment runAlignment = WrapAlignment.center;
  static const originalPriorities = ['Rent', 'Savings', 'Travel'];
  final priorities = originalPriorities.toList();
  bool keepFirst = false;
  bool growChart = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), unit = theme.textTheme.bodyLarge!.fontSize!;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(unit * 2),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: unit * 38),
              child: layout.Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: unit,
                children: [
                  Text('Layout preview', style: theme.textTheme.headlineMedium),
                  layout.Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    spacing: unit,
                    children: [
                      Text('Preview width', style: theme.textTheme.labelLarge),
                      layout.Expanded(
                        child: Slider(
                          value: fraction,
                          min: .35,
                          max: 1,
                          label: '${(fraction * 100).round()}%',
                          semanticFormatterCallback: (value) => '${(value * 100).round()} percent',
                          onChanged: (value) => setState(() => fraction = value),
                        ),
                      ),
                    ],
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final width = math.max(unit * 4, constraints.maxWidth * fraction);
                      final controls = [
                        _alignmentMenu('Chip alignment', alignment, (value) => setState(() => alignment = value)),
                        _alignmentMenu(
                          'When wrapped',
                          overflowAlignment,
                          (value) => setState(() => overflowAlignment = value),
                          reset: () => setState(() => overflowAlignment = null),
                        ),
                        _alignmentMenu('Run alignment', runAlignment, (value) => setState(() => runAlignment = value)),
                      ];
                      Widget toolbar(bool compacts) {
                        // Keep the fixed actions readable, even on very narrow screens.
                        final scale = MediaQuery.textScalerOf(context).scale(18) / 18;
                        final minimum = (compacts ? 252.0 : 324.0) * math.max(1.0, scale);
                        return SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: math.max(minimum, width),
                            child: PhotoToolbar(compacts: compacts),
                          ),
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: unit / 2,
                        children: [
                          Text(PhotoToolbar.ellipsisTitle, style: theme.textTheme.labelLarge),
                          toolbar(false),
                          Text(PhotoToolbar.compactTitle, style: theme.textTheme.labelLarge),
                          toolbar(true),
                          Text('Account overview', style: theme.textTheme.titleMedium),
                          SizedBox(
                            key: const ValueKey('preview'),
                            width: width,
                            child: AccountPreview(
                              alignment: alignment,
                              overflowAlignment: overflowAlignment,
                              runAlignment: runAlignment,
                            ),
                          ),
                          if (constraints.maxWidth >=
                              controls.length * 12 * MediaQuery.textScalerOf(context).scale(unit))
                            Row(
                              spacing: unit,
                              children: [for (final control in controls) Expanded(child: control)],
                            )
                          else
                            ...controls,
                        ],
                      );
                    },
                  ),
                  Text('Drag to change priority', style: theme.textTheme.titleMedium),
                  SwitchListTile(
                    key: const ValueKey('keep-first'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Keep first priority in place'),
                    value: keepFirst,
                    onChanged: (value) => setState(() => keepFirst = value),
                  ),
                  priorityGrid(
                    priorities,
                    unit,
                    (move) => setState(() => move.applyTo(priorities)),
                    () => setState(() => priorities.setAll(0, originalPriorities)),
                    keepFirst: keepFirst,
                  ),
                  SwitchListTile(
                    key: const ValueKey('grow-chart'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow chart to grow'),
                    value: growChart,
                    onChanged: (value) => setState(() => growChart = value),
                  ),
                  _spendingChart(growChart ? layout.RemainingMin.grow : layout.RemainingMin.fixed, theme.textTheme),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// The surrounding scroll view leaves height unbounded. The title can wrap
// without the chart having to know its height or the space between them.
Widget _spendingChart(layout.RemainingMin mode, TextTheme text) {
  const daily = [('Mon', 42), ('Tue', 68), ('Wed', 35), ('Thu', 76), ('Fri', 55), ('Sat', 92), ('Sun', 48)];
  return ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 200),
    child: layout.Column(
      key: const ValueKey('spending'),
      spacing: 10,
      children: [
        Text('Daily spending this week', style: text.titleMedium),
        layout.FlexItem(
          remainingMin: mode,
          child: LayoutBuilder(
            builder: (_, bounds) => SizedBox(
              key: const ValueKey('spending-chart'),
              height: 260,
              child: Column(
                spacing: 8,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: 8,
                      children: [
                        for (final (day, euros) in daily)
                          Expanded(
                            child: Tooltip(
                              message: '$day · €$euros',
                              child: FractionallySizedBox(
                                heightFactor: euros / 100,
                                child: const DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: DemoColors.blue,
                                    borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text('Minimum chart height ${bounds.minHeight.round()} px', style: text.bodySmall),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _alignmentMenu(String label, WrapAlignment? value, ValueChanged<WrapAlignment> select, {VoidCallback? reset}) =>
    DropdownButtonFormField<WrapAlignment>(
      key: ValueKey(label),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: [
        if (reset != null) const DropdownMenuItem<WrapAlignment>(child: Text('Same as chips')),
        for (final mode in WrapAlignment.values)
          DropdownMenuItem(
            value: mode,
            child: Text(switch (mode) {
              WrapAlignment.start => 'Start',
              WrapAlignment.end => 'End',
              WrapAlignment.center => 'Center',
              WrapAlignment.spaceBetween => 'Space between',
              WrapAlignment.spaceAround => 'Space around',
              WrapAlignment.spaceEvenly => 'Space evenly',
            }, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (mode) {
        if (mode == null) {
          reset?.call();
        } else {
          select(mode);
        }
      },
    );

Widget movable(String name, {bool locked = false}) => layout.ReorderableItem(
  key: ValueKey(name),
  child: layout.ReorderableDragStartListener(
    child: Material(
      type: MaterialType.transparency,
      child: Chip(
        avatar: locked ? const Icon(Icons.lock_outline, semanticLabel: 'Locked') : const Icon(Icons.drag_indicator),
        label: Text(name, overflow: TextOverflow.ellipsis),
      ),
    ),
  ),
);

/// Compare two ways to fit the same actions after the spacer runs out.
class PhotoToolbar extends StatelessWidget {
  const PhotoToolbar({super.key, required this.compacts});

  static const ellipsisTitle = 'Shrinkable Flex with middle ellipsis';
  static const compactTitle = 'Shrinkable Flex with compact labels';

  final bool compacts;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.2, letterSpacing: 0);

    Widget action(String label, String short, IconData icon, Color fill, Color ink) => layout.Shrinkable(
      child: _ToolbarButton(
        key: ValueKey(label),
        color: fill,
        child: adaptive.Text(
          adaptive.TextContent.plain(label),
          style: style.copyWith(color: ink),
          semanticsLabel: label,
          ellipsis: adaptive.TextEllipsis.middle,
          compacts: compacts ? [adaptive.TextContent.plain(short), _iconLabel(icon)] : const [],
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: DemoColors.canvas, borderRadius: BorderRadius.circular(14)),
      child: layout.Row(
        gapBetween: (_, _) => 8,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          action('Save all selected photos', 'Save', Icons.save_alt_rounded, DemoColors.blue, DemoColors.onText),
          const layout.Spacer(),
          action('Add to album', 'Add', Icons.add_rounded, DemoColors.tint(DemoColors.blue, .16), DemoColors.text),
          layout.FlexItem(
            shrink: 0,
            child: _ToolbarButton(
              key: const ValueKey('Share'),
              color: DemoColors.background,
              child: Text('Share', style: style.copyWith(color: DemoColors.text)),
            ),
          ),
          const layout.FlexItem(
            shrink: 0,
            child: SizedBox.square(
              key: ValueKey('More actions'),
              dimension: 44,
              child: Icon(Icons.more_horiz_rounded, semanticLabel: 'More actions', color: DemoColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

adaptive.TextContent _iconLabel(IconData icon) => adaptive.TextContent.plain(
  String.fromCharCode(icon.codePoint),
  style: TextStyle(fontFamily: icon.fontFamily, fontSize: 22, fontWeight: FontWeight.normal, height: 1),
);

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({super.key, required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    constraints: const BoxConstraints(minHeight: 44),
    child: Center(widthFactor: 1, heightFactor: 1, child: child),
  );
}

/// Named areas share fractional tracks, including two row spans and two column spans.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({super.key});

  static const areas = ['Housing Housing Travel', 'Groceries Transport Travel', 'Groceries Savings Savings'];
  // Keep the tracks proportional even when a label has a large intrinsic width.
  static const _unit = layout.Track.minmax(layout.Track.px(0), layout.Track.fr(1));
  static const _double = layout.Track.minmax(layout.Track.px(0), layout.Track.fr(2));
  static const columns = [_unit, _double, _unit];
  static const rows = [_unit, _unit, _unit];
  static const gap = 12.0;
  static final categories = [
    (name: 'Housing', icon: Icons.home_rounded, fill: DemoColors.tint(DemoColors.blue, .32), ink: DemoColors.text),
    (name: 'Travel', icon: Icons.flight_rounded, fill: DemoColors.tint(DemoColors.blue, .16), ink: DemoColors.text),
    (
      name: 'Groceries',
      icon: Icons.shopping_basket_rounded,
      fill: DemoColors.tint(DemoColors.green, .16),
      ink: DemoColors.text,
    ),
    (
      name: 'Transport',
      icon: Icons.directions_bus_rounded,
      fill: DemoColors.tint(DemoColors.gray, .16),
      ink: DemoColors.text,
    ),
    (name: 'Savings', icon: Icons.savings_rounded, fill: DemoColors.tint(DemoColors.green, .32), ink: DemoColors.text),
  ];

  @override
  Widget build(BuildContext context) => layout.Grid(
    areas: areas,
    columns: columns,
    rows: rows,
    expandHeight: true,
    columnGap: gap,
    rowGap: gap,
    children: [
      for (final item in categories)
        layout.GridPlacement(
          area: item.name,
          child: DecoratedBox(
            decoration: BoxDecoration(color: item.fill, borderRadius: BorderRadius.circular(14)),
            child: LayoutBuilder(
              builder: (context, bounds) => FittedBox(
                fit: BoxFit.scaleDown,
                child: Flex(
                  direction: bounds.maxHeight > bounds.maxWidth ? Axis.vertical : Axis.horizontal,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    Icon(item.icon, color: item.ink, size: 34),
                    Text(
                      item.name,
                      style: TextStyle(color: item.ink, fontSize: 21, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// The same interactive card can be embedded at any available width.
class AccountPreview extends StatefulWidget {
  const AccountPreview({super.key, required this.alignment, this.overflowAlignment, required this.runAlignment});

  final WrapAlignment alignment, runAlignment;
  final WrapAlignment? overflowAlignment;

  @override
  State<AccountPreview> createState() => _AccountPreviewState();
}

class _AccountPreviewState extends State<AccountPreview> {
  bool expanded = false;
  final labels = ['Personal', 'EUR', 'Active'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), unit = theme.textTheme.bodyLarge!.fontSize!;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DemoColors.background,
        border: Border.all(color: DemoColors.divider),
        borderRadius: BorderRadius.circular(unit),
      ),
      child: Padding(
        padding: EdgeInsets.all(unit),
        child: layout.Grid(
          key: const ValueKey('grid'),
          columns: const [
            layout.Track.minmax(layout.Track.px(0), layout.Track.fr(2)),
            layout.Track.minmax(layout.Track.px(0), layout.Track.fr(1)),
          ],
          columnGap: unit,
          rowGap: unit,
          children: [
            layout.GridPlacement(
              columnStart: 1,
              columnSpan: 2,
              child: layout.Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                gapBetween: (_, _) => unit / 2,
                children: [
                  layout.Shrinkable(
                    minMain: 0,
                    child: Text(
                      'Everyday account',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const layout.Spacer(),
                  layout.FlexItem(
                    shrink: layout.FlexShrink.auto,
                    minMain: 0,
                    adaptive: layout.AdaptiveSize(expanded: unit * 6, compact: unit * 1.5, threshold: unit * 5),
                    child: LayoutBuilder(
                      builder: (context, bounds) => bounds.maxWidth < unit * 5
                          ? Icon(Icons.receipt_long, size: unit * 1.5, semanticLabel: 'Statement')
                          : SizedBox(width: unit * 6, child: const Text('Statement')),
                    ),
                  ),
                ],
              ),
            ),
            const Text('Balance available after scheduled payments', key: ValueKey('description')),
            Text(
              '€240',
              style: theme.textTheme.titleLarge?.copyWith(color: DemoColors.blue, fontWeight: FontWeight.bold),
            ),
            layout.GridPlacement(
              columnSpan: 2,
              child: layout.ReorderableWrap(
                onMove: (move) => setState(() => move.applyTo(labels)),
                spacing: unit / 2,
                runSpacing: unit / 2,
                children: [for (final label in labels) movable(label)],
              ),
            ),
            layout.GridPlacement(
              columnSpan: 2,
              child: layout.Wrap.columns(
                columns: 3,
                spacing: unit / 2,
                runSpacing: unit / 2,
                children: const [
                  layout.WrapItem(span: 2, child: Text('Next payment')),
                  Text('€80'),
                  layout.Expanded(flex: 2, child: Text('Rent')),
                  layout.WrapItem(span: 2, child: Text('Friday')),
                ],
              ),
            ),
            layout.GridPlacement(
              columnSpan: 2,
              child: Container(
                key: const ValueKey('categories'),
                decoration: BoxDecoration(color: DemoColors.canvas, borderRadius: BorderRadius.circular(12)),
                constraints: BoxConstraints(minHeight: unit * (expanded ? 13 : 6)),
                padding: EdgeInsets.all(unit / 2),
                child: categoryWrap(
                  expanded,
                  unit,
                  () => setState(() => expanded = !expanded),
                  alignment: widget.alignment,
                  overflowAlignment: widget.overflowAlignment,
                  runAlignment: widget.runAlignment,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget priorityGrid(
  List<String> priorities,
  double unit,
  ValueChanged<layout.ReorderMove> onMove,
  VoidCallback onReset, {
  bool keepFirst = false,
}) => layout.ReorderableGrid(
  canDrag: (index) => !keepFirst || index != 0,
  canMove: (move) => !keepFirst || move.finalIndex != 0,
  onMove: onMove,
  columns: const [layout.Track.fr(1), layout.Track.fr(1), layout.Track.maxContent()],
  rowGap: unit / 2,
  columnGap: unit / 2,
  children: [
    movable(priorities.first, locked: keepFirst),
    movable(priorities[1]),
    layout.GridPlacement(columnSpan: 2, child: movable(priorities.last)),
    layout.GridPlacement(
      columnStart: 3,
      rowStart: 1,
      rowSpan: 2,
      child: IconButton(tooltip: 'Reset priorities', onPressed: onReset, icon: const Icon(Icons.restart_alt)),
    ),
  ],
);

Widget categoryWrap(
  bool expanded,
  double unit,
  VoidCallback toggle, {
  required WrapAlignment alignment,
  WrapAlignment? overflowAlignment,
  required WrapAlignment runAlignment,
}) => layout.Wrap(
  alignment: alignment,
  overflowAlignment: overflowAlignment,
  runAlignment: runAlignment,
  maxRuns: 1,
  expanded: expanded,
  spacing: unit / 2,
  runSpacing: unit / 2,
  overflowBuilder: (_, hidden) => TextButton(
    key: const ValueKey('toggle-categories'),
    onPressed: toggle,
    child: Text(expanded ? 'Collapse' : '+$hidden'),
  ),
  children: [
    for (final name in [
      'Housing',
      'Groceries',
      'Transport',
      'Entertainment',
      'Utilities',
      'Health',
      'Savings',
      'Travel',
    ])
      Chip(label: Text(name, overflow: TextOverflow.ellipsis)),
  ],
);
