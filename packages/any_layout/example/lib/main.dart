import 'dart:math' as math;

import 'package:any_layout/any_layout.dart' as layout;
import 'package:flutter/material.dart';

void main() => runApp(const LayoutExample());

/// Resize the preview or browser window to exercise all three layouts.
class LayoutExample extends StatelessWidget {
  const LayoutExample({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Layout example',
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff315d50))),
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
  bool expanded = false;
  final labels = ['Personal', 'EUR', 'Active'];
  static const originalPriorities = ['Rent', 'Savings', 'Travel'];
  final priorities = originalPriorities.toList();

  ReorderCallback reorder(List<String> items) => (from, to) {
    setState(() => items.insert(to > from ? to - 1 : to, items.removeAt(from)));
  };

  Widget movable(String name) => layout.ReorderableItem(
    key: ValueKey(name),
    child: layout.ReorderableDragStartListener(
      child: Chip(
        avatar: const Icon(Icons.drag_indicator),
        label: Text(name, overflow: TextOverflow.ellipsis),
      ),
    ),
  );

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
                  Text('Account overview', style: theme.textTheme.headlineMedium),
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
                      return Align(
                        alignment: AlignmentDirectional.topStart,
                        child: SizedBox(
                          key: const ValueKey('preview'),
                          width: width,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainer,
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
                                            style: theme.textTheme.titleLarge,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const layout.Spacer(),
                                        layout.FlexItem(
                                          shrink: layout.FlexShrink.auto,
                                          minMain: 0,
                                          adaptive: layout.AdaptiveSize(
                                            expanded: unit * 6,
                                            compact: unit * 1.5,
                                            threshold: unit * 5,
                                          ),
                                          child: LayoutBuilder(
                                            builder: (context, bounds) => bounds.maxWidth < unit * 5
                                                ? Icon(Icons.receipt_long, size: unit * 1.5, semanticLabel: 'Statement')
                                                : SizedBox(width: unit * 6, child: const Text('Statement')),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Text(
                                    'Balance available after scheduled payments',
                                    key: ValueKey('description'),
                                  ),
                                  Text('€240', style: theme.textTheme.titleMedium),
                                  layout.GridPlacement(
                                    columnSpan: 2,
                                    child: layout.ReorderableWrap(
                                      onReorder: reorder(labels),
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
                                    child: layout.Wrap(
                                      maxRuns: 1,
                                      expanded: expanded,
                                      spacing: unit / 2,
                                      runSpacing: unit / 2,
                                      overflowBuilder: (_, hidden) => TextButton(
                                        key: const ValueKey('toggle-categories'),
                                        onPressed: () => setState(() => expanded = !expanded),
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
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Text('Drag to change priority', style: theme.textTheme.titleMedium),
                  layout.ReorderableGrid(
                    onReorder: reorder(priorities),
                    columns: const [layout.Track.fr(1), layout.Track.fr(1), layout.Track.maxContent()],
                    rowGap: unit / 2,
                    columnGap: unit / 2,
                    children: [
                      movable(priorities.first),
                      movable(priorities[1]),
                      layout.GridPlacement(columnSpan: 2, child: movable(priorities.last)),
                      layout.GridPlacement(
                        columnStart: 3,
                        rowStart: 1,
                        rowSpan: 2,
                        child: IconButton(
                          tooltip: 'Reset priorities',
                          onPressed: () => setState(() => priorities.setAll(0, originalPriorities)),
                          icon: const Icon(Icons.restart_alt),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
