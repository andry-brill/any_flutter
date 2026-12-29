import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' hide Text;
import 'package:flutter/widgets.dart' as flutter show Text;

import 'content.dart';
import 'ellipsis.dart';
import 'measured.dart';
import 'modifiers.dart';
import 'presentation.dart';

/// Displays the first presentation that fits, or abbreviates the last one.
///
/// The primary presentation is always tried first. Use [compacts] in descending
/// order of preference. Only the visible alternative contributes semantics
/// and participates in selection. In a Flutter SelectionArea, custom ellipses
/// copy as three periods and a stretched gap copies as two spaces.
class Text extends StatelessWidget {
  /// Displays [content] with optional [compacts] in order of preference.
  ///
  /// Each [TextSource] can resolve to [TextContent.plain], [TextContent.rich]
  /// or [TextContent.stretched]. All eligible alternatives resolve during build.
  const Text(
    this.content, {
    super.key,
    this.compacts = const [],
    this.style,
    this.softWrap,
    this.maxLines = 1,
    this.ellipsis,
    this.overflow,
    this.textAlign,
    this.textDirection,
    this.textScaler,
    this.locale,
    this.modifiers = const [],
    this.requiredModifiers = const [],
    this.semanticsLabel,
  });

  /// The primary presentation before fitting.
  final TextSource content;

  /// Complete alternatives in preference order, used only for one line.
  final List<TextSource> compacts;

  /// Base typography shared by all alternatives.
  final TextStyle? style;

  /// Whether ordinary text can wrap at soft line breaks.
  /// Defaults to [DefaultTextStyle.softWrap]. Use false with [TextOverflow.clip]
  /// to clip each line at the available width.
  final bool? softWrap;

  /// Positive line limit, or null to inherit the limit for ordinary text.
  final int? maxLines;

  /// Placement for overflow. Defaults to end for labels and middle for pairs.
  final TextEllipsis? ellipsis;

  /// Native overflow for ordinary text. Defaults to ellipsis for finite limits.
  final TextOverflow? overflow;

  /// Paragraph alignment for ordinary labels.
  final TextAlign? textAlign;

  /// Base direction for text shaping. Defaults to the surrounding direction.
  final TextDirection? textDirection;

  /// Text scaling, inherited from MediaQuery by default.
  final TextScaler? textScaler;

  /// Locale used for font selection.
  final Locale? locale;

  /// Transformations applied in descending priority order before fitting.
  /// Each presentation can replace this list with [TextContent.modifiers].
  final List<TextModifier> modifiers;

  /// Adapter transformations retained when a presentation replaces [modifiers].
  /// An explicit [WhitespaceModifier] overrides the adapter's whitespace default.
  final List<TextModifier> requiredModifiers;

  /// Accessible label in place of the selected presentation's full text.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final registrar = SelectionContainer.maybeOf(context);
    final children = prepareText<Widget>(
      content,
      context: context,
      compacts: compacts,
      style: style,
      maxLines: maxLines,
      ellipsis: ellipsis,
      overflow: overflow,
      textAlign: textAlign,
      textDirection: textDirection,
      textScaler: textScaler,
      locale: locale,
      modifiers: modifiers,
      requiredModifiers: requiredModifiers,
      native: (span, base, policy) => flutter.Text.rich(
        span,
        style: base,
        textAlign: textAlign,
        textDirection: textDirection,
        textScaler: textScaler,
        locale: locale,
        softWrap: softWrap,
        overflow: policy,
        maxLines: maxLines,
        semanticsLabel: semanticsLabel,
      ),
      measured: (text) =>
          registrar == null ? _EllipsizedText(text, semanticsLabel) : _SelectableText(text, semanticsLabel),
    );
    if (children.length == 1) return children.single;
    if (registrar == null) return _CompactText(children: children);
    return _SelectableCompacts(registrar, children);
  }
}

typedef _CompactSelection = ({ValueChanged<int> select, Set<int> fragmented});

/// Selects complete text presentations already resolved and normalized to one line.
class _CompactText extends MultiChildRenderObjectWidget {
  const _CompactText({required super.children, this.selection}) : assert(children.length > 0);

  final _CompactSelection? selection;

  @override
  _RenderCompactText createRenderObject(BuildContext context) => _RenderCompactText(selection);

  @override
  void updateRenderObject(BuildContext context, _RenderCompactText renderObject) {
    renderObject.selection = selection;
  }
}

class _CompactParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderCompactText extends RenderBox with ContainerRenderObjectMixin<RenderBox, _CompactParentData> {
  _RenderCompactText(this.selection);
  _CompactSelection? selection;
  RenderBox? _selected;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CompactParentData) child.parentData = _CompactParentData();
  }

  Iterable<RenderBox> get _candidates sync* {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      yield child;
    }
  }

  (int, RenderBox) _choose(double width) =>
      choosePresentation(_candidates.indexed, width, (item) => item.$2.getMaxIntrinsicWidth(double.infinity));

  @override
  double computeMinIntrinsicWidth(double height) {
    var width = double.infinity;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      width = math.min(width, child.getMinIntrinsicWidth(height));
    }
    return width;
  }

  @override
  double computeMaxIntrinsicWidth(double height) => firstChild!.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) => _choose(width).$2.getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _choose(width).$2.getMaxIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) => _choose(constraints.maxWidth).$2.getDryLayout(constraints);

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) =>
      _choose(constraints.maxWidth).$2.getDryBaseline(constraints, baseline);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => _selected?.getDistanceToActualBaseline(baseline);

  @override
  void performLayout() {
    final (index, selected) = _choose(constraints.maxWidth);
    selected.layout(constraints, parentUsesSize: true);
    size = selected.size;
    if (selection case final selection?) {
      // Flutter sorts fragments by geometry even in an inactive paragraph.
      if (selection.fragmented.isNotEmpty) {
        for (final (i, child) in _candidates.indexed) {
          if (i != index && selection.fragmented.contains(i)) child.layout(constraints, parentUsesSize: true);
        }
      }
      selection.select(index);
    }
    if (_selected != selected) {
      _selected = selected;
      markNeedsSemanticsUpdate();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) => context.paintChild(_selected!, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _selected!.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_selected != null) visitor(_selected!);
  }
}

// All candidates are mounted for intrinsic measurement. Forward registrations
// only from the chosen subtree, including selections inside native WidgetSpans.
class _SelectableCompacts extends StatefulWidget {
  const _SelectableCompacts(this.registrar, this.children);

  final SelectionRegistrar registrar;
  final List<Widget> children;

  @override
  State<_SelectableCompacts> createState() => _SelectableCompactsState();
}

class _SelectableCompactsState extends State<_SelectableCompacts> {
  final List<_CandidateRegistrar> _registrars = [];
  _CandidateRegistrar? _active;

  // RenderParagraph splits selectable text on U+FFFC, whether it comes
  // from a WidgetSpan or appears literally in a run of text.
  static final _placeholder = String.fromCharCode(PlaceholderSpan.placeholderCodeUnit);

  static bool _isFragmented(InlineSpan text) =>
      !text.visitChildren((span) => span is TextSpan && !(span.text?.contains(_placeholder) ?? false));

  void _select(int index) {
    final next = _registrars[index];
    if (_active != next) {
      _active?.target = null;
      _active = next;
    }
    next.target = widget.registrar;
  }

  @override
  Widget build(BuildContext context) {
    while (_registrars.length < widget.children.length) {
      _registrars.add(_CandidateRegistrar());
    }
    _registrars.length = widget.children.length;
    if (_active != null) _active!.target = widget.registrar;
    return _CompactText(
      selection: (
        select: _select,
        fragmented: {
          for (final (i, child) in widget.children.indexed)
            if (child is flutter.Text && _isFragmented(child.textSpan!)) i,
        },
      ),
      children: [
        for (final (i, child) in widget.children.indexed)
          SelectionRegistrarScope(registrar: _registrars[i], child: child),
      ],
    );
  }
}

class _CandidateRegistrar implements SelectionRegistrar {
  final _children = <Selectable>{};
  SelectionRegistrar? _target;

  set target(SelectionRegistrar? value) {
    if (_target == value) return;
    for (final child in _children) {
      _target?.remove(child);
      if (child.value.hasSelection) {
        // Clearing a native selection queries handle geometry, which is not
        // available while the compact parent is laying out its children.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_children.contains(child) && _target == value) child.dispatchSelectionEvent(const ClearSelectionEvent());
        });
      }
      value?.add(child);
    }
    _target = value;
  }

  @override
  void add(Selectable selectable) {
    _children.add(selectable);
    _target?.add(selectable);
  }

  @override
  void remove(Selectable selectable) {
    _children.remove(selectable);
    _target?.remove(selectable);
  }
}

class _EllipsizedText extends LeafRenderObjectWidget {
  const _EllipsizedText(this.text, this.label);

  final MeasuredText text;
  final String? label;

  @override
  _RenderEllipsizedText createRenderObject(BuildContext context) => _RenderEllipsizedText(text, label);

  @override
  void updateRenderObject(BuildContext context, _RenderEllipsizedText renderObject) => renderObject.update(text, label);
}

class _RenderEllipsizedText extends RenderBox with RelayoutWhenSystemFontsChangeMixin {
  _RenderEllipsizedText(this._text, this._label);
  MeasuredText _text;
  String? _label;
  MeasuredLayout? _layout;

  void update(MeasuredText text, String? label) {
    if (_text != text) {
      _text = text;
      _layout?.dispose();
      _layout = null;
      markNeedsLayout();
    }
    if (_label != label) {
      _label = label;
      markNeedsSemanticsUpdate();
    }
  }

  @override
  void systemFontsDidChange() {
    _layout?.dispose();
    _layout = null;
    super.systemFontsDidChange();
  }

  // Speculative measurements must not replace the selected or painted line.
  T _measure<T>(T Function(MeasuredLayout layout) measure) {
    final layout = MeasuredLayout(_text);
    try {
      return measure(layout);
    } finally {
      layout.dispose();
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => _measure((layout) => layout.naturalWidth);

  @override
  double computeMinIntrinsicHeight(double width) => computeDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) => computeMinIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) => _measure((layout) => layout.layout(constraints));

  @override
  double computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) => _measure((layout) {
    layout.layout(constraints);
    return layout.baseline(baseline);
  });

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => _layout?.baseline(baseline);

  @override
  void performLayout() {
    _layout ??= MeasuredLayout(_text);
    size = _layout!.layout(constraints);
  }

  @override
  void paint(PaintingContext context, Offset offset) => _layout!.paint(context.canvas, offset);

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = true;
    final end = _text.end;
    config.label = _label ?? _text.start.toPlainText() + (end == null ? '' : stretchedSeparator + end.toPlainText());
    config.textDirection = _text.direction;
  }

  @override
  void dispose() {
    _layout?.dispose();
    super.dispose();
  }
}

/// Let native paragraphs own the actual glyphs, selection geometry, highlights
/// and handles. Only the fitted spans are exposed to the selection registrar.
class _SelectableText extends AbstractLayoutBuilder<FittedLine> {
  const _SelectableText(this.text, this.label);

  final MeasuredText text;
  final String? label;

  @override
  _RenderSelectableText createRenderObject(BuildContext context) => _RenderSelectableText(text, label);

  @override
  void updateRenderObject(BuildContext context, _RenderSelectableText renderObject) => renderObject.update(text, label);

  @override
  Widget Function(BuildContext, FittedLine) get builder => (context, line) {
    final selection = DefaultSelectionStyle.of(context);
    final registrar = SelectionContainer.maybeOf(context);
    Widget paragraph(TextSpan span) => RichText(
      text: span,
      textAlign: text.textAlign,
      textDirection: text.direction,
      textScaler: text.scaler,
      locale: text.locale,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      selectionRegistrar: registrar,
      selectionColor: selection.selectionColor ?? DefaultSelectionStyle.defaultColor,
    );

    final end = line.end;
    return MouseRegion(
      cursor: selection.mouseCursor ?? SystemMouseCursors.text,
      child: end == null
          ? paragraph(line.start)
          : Stack(
              clipBehavior: Clip.none,
              textDirection: TextDirection.ltr,
              children: [
                Positioned(left: 0, top: 0, child: paragraph(line.start)),
                // Stretch only the two separator spaces. The transform also
                // maps pointer positions and selection handles into the gap.
                if (line.endOffset > line.startWidth)
                  Positioned(
                    left: line.startWidth,
                    width: line.endOffset - line.startWidth,
                    top: 0,
                    height: line.height,
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: paragraph(
                        const TextSpan(
                          text: stretchedSeparator,
                          style: TextStyle(color: Color(0)),
                        ),
                      ),
                    ),
                  ),
                Positioned(left: line.endOffset, top: 0, child: paragraph(end)),
              ],
            ),
    );
  };
}

class _RenderSelectableText extends _RenderEllipsizedText
    with
        RenderObjectWithChildMixin<RenderBox>,
        RenderObjectWithLayoutCallbackMixin,
        RenderAbstractLayoutBuilderMixin<FittedLine, RenderBox> {
  _RenderSelectableText(super.text, super.label);

  @override
  FittedLine get layoutInfo => _layout!.line;

  @override
  void performLayout() {
    super.performLayout();
    runLayoutCallback();
    child!.layout(BoxConstraints.tight(size));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      child!.hitTest(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => context.paintChild(child!, offset);

  // Keep the full spoken label once, even when the glyphs are truncated.
  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {}
}
