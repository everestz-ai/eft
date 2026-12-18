import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// [child] with [drawer], when given, to its right. [child] keeps its state
/// as the drawer opens and closes, and the divider between them can be
/// dragged to widen or narrow the drawer.
///
/// The drawer extent starts at [initialDrawerExtent] and keeps that size as
/// the available width changes; the child absorbs the difference. Neither
/// pane goes below its minimum: when the space cannot hold both minimums,
/// the layout is built at the minimum total and clipped at the far end.
///
/// Requires bounded width and height. The split fills the width and
/// height its parent bounds, whether or not the drawer is shown, so
/// toggling the drawer never resizes it in a loose parent.
class FileTreeSplit extends StatefulWidget {
  /// Creates a split with [child] beside [drawer], when given.
  ///
  /// The drawer starts at [initialDrawerExtent] wide, never shrinks below
  /// [minDrawerExtent], and never squeezes [child] below
  /// [minChildExtent].
  const new({
    required this.child,
    this.drawer,
    this.initialDrawerExtent = defaultDrawerExtent,
    this.minChildExtent = defaultMinChildExtent,
    this.minDrawerExtent = defaultMinDrawerExtent,
    this.dividerColor,
    this.onDrawerExtentChanged,
    super.key,
  });

  /// Default starting width of the drawer, in logical pixels.
  static const double defaultDrawerExtent = 280;

  /// Default narrowest width of [child], in logical pixels.
  static const double defaultMinChildExtent = 280;

  /// Default narrowest width of [drawer], in logical pixels.
  static const double defaultMinDrawerExtent = 200;

  /// The narrowest width that holds [child] and [drawer] side by side at
  /// their default minimums.
  static const double minExtent =
      defaultMinChildExtent + defaultMinDrawerExtent;

  /// Shown to the right of [child]; hidden entirely when null.
  final Widget? drawer;

  /// The main content, beside [drawer]; keeps its state as the drawer opens
  /// and closes.
  final Widget child;

  /// Drawer width before the user drags the divider.
  final double initialDrawerExtent;

  /// Narrowest width [child] is laid out at.
  final double minChildExtent;

  /// Narrowest width [drawer] is laid out at.
  final double minDrawerExtent;

  /// Divider line color. Defaults to the theme's divider color.
  final Color? dividerColor;

  /// Called whenever the user changes the drawer width by dragging,
  /// with the keyboard, or through semantics actions.
  final ValueChanged<double>? onDrawerExtentChanged;

  @override
  State<FileTreeSplit> createState() => _FileTreeSplitState();
}

class _FileTreeSplitState extends State<FileTreeSplit> {
  static const _dividerHitExtent = 8.0;

  final GlobalKey _child = GlobalKey();

  /// Where the divider was dragged to; null until the user drags.
  double? _drawerExtent;

  /// Last layout total, so drags can clamp before the next frame builds.
  double _total = 0;

  /// Directionality as of the last layout; read by [_dragByAmount], the
  /// stable tear-off handed to the divider, so drags allocate no closures.
  bool _rtl = false;

  void _dragByAmount(double dx) => _dragBy(dx, _rtl);

  @override
  void didUpdateWidget(FileTreeSplit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialDrawerExtent != widget.initialDrawerExtent ||
        oldWidget.minChildExtent != widget.minChildExtent ||
        oldWidget.minDrawerExtent != widget.minDrawerExtent) {
      _drawerExtent = null;
    }
  }

  double _clamp(double extent) {
    final maxExtent = math.max(
      widget.minDrawerExtent,
      _total - widget.minChildExtent,
    );
    return extent.clamp(widget.minDrawerExtent, maxExtent);
  }

  void _setExtent(double extent) {
    final clamped = _clamp(extent);
    if (clamped == _drawerExtent) return;
    setState(() => _drawerExtent = clamped);
    widget.onDrawerExtentChanged?.call(clamped);
  }

  // In LTR the drawer is on the right: dragging right (+dx) shrinks it.
  // In RTL the row flips, so the sign flips with it.
  void _dragBy(double dx, bool rtl) {
    final current = _drawerExtent ?? widget.initialDrawerExtent;
    _setExtent(current + (rtl ? dx : -dx));
  }

  /// Applies a direct change to the drawer extent (positive widens).
  /// Keyboard arrows convert their physical direction to this before
  /// calling; drags go through [_dragBy] instead.
  void _applyExtentDelta(double delta) {
    final current = _drawerExtent ?? widget.initialDrawerExtent;
    _setExtent(current + delta);
  }

  @override
  Widget build(BuildContext context) {
    final child = KeyedSubtree(key: _child, child: widget.child);
    final drawer = widget.drawer;
    if (drawer == null) {
      // No divider to lay out, but keep the split's size stable: fill
      // whichever dimensions the parent bounded (the with-drawer
      // layout fills both) instead of collapsing to the child's
      // natural size in a loose parent. Unbounded dimensions wrap
      // the child, so the split can shrink-wrap in a scroll view.
      return LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          width: constraints.maxWidth.isFinite ? constraints.maxWidth : null,
          height: constraints.maxHeight.isFinite ? constraints.maxHeight : null,
          child: child,
        ),
      );
    }

    // The panes are the caller's widget instances, so a drag rebuild
    // only re-lays them out at their new widths; their subtrees are
    // skipped (identical widgets) rather than rebuilt per drag tick.
    return LayoutBuilder(builder: _buildPanes);
  }

  Widget _buildPanes(BuildContext context, BoxConstraints constraints) {
    final drawer = widget.drawer!;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    _rtl = rtl;

    final width = constraints.maxWidth;
    assert(width.isFinite, 'FileTreeSplit needs bounded width');
    assert(
      constraints.maxHeight.isFinite,
      'FileTreeSplit needs bounded height',
    );
    final total = math.max(
      width,
      widget.minChildExtent + widget.minDrawerExtent,
    );
    _total = total;

    final drawerExtent = _clamp(_drawerExtent ?? widget.initialDrawerExtent);
    final childExtent = total - drawerExtent;
    final child = KeyedSubtree(key: _child, child: widget.child);

    // The divider overlays the boundary (like desktop split panes):
    // the two panes always add up to the full width, and the 8px hit
    // area straddles the seam.
    final row = Stack(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: childExtent, child: child),
            SizedBox(width: drawerExtent, child: drawer),
          ],
        ),
        PositionedDirectional(
          start: childExtent - _dividerHitExtent / 2,
          top: 0,
          bottom: 0,
          width: _dividerHitExtent,
          child: _SplitDivider(
            color: widget.dividerColor,
            onDragBy: _dragByAmount,
            onNudge: _applyExtentDelta,
            extent: drawerExtent,
            minExtent: widget.minDrawerExtent,
            maxExtent: total - widget.minChildExtent,
            rtl: rtl,
          ),
        ),
      ],
    );

    if (total <= width) return row;
    // Both minimums do not fit: build at the minimum total and clip
    // the far end, rather than squeezing a pane below its minimum.
    return ClipRect(
      child: OverflowBox(
        alignment: AlignmentDirectional.topStart,
        maxWidth: total,
        child: row,
      ),
    );
  }
}

class _SplitDivider extends StatefulWidget {
  const new({
    required this.color,
    required this.onDragBy,
    required this.onNudge,
    required this.extent,
    required this.minExtent,
    required this.maxExtent,
    required this.rtl,
  });

  final Color? color;
  final ValueChanged<double> onDragBy;

  /// Keyboard/semantics step: a direct extent change, positive widens
  /// the drawer regardless of direction.
  final ValueChanged<double> onNudge;
  final double extent;
  final double minExtent;
  final double maxExtent;
  final bool rtl;

  @override
  State<_SplitDivider> createState() => _SplitDividerState();
}

class _SplitDividerState extends State<_SplitDivider> {
  static const _step = 8.0;

  // Built once: the maps capture this state and read the current widget
  // props, so rebuilding the divider per drag tick allocates neither.
  static const _shortcuts = <ShortcutActivator, Intent>{
    // Arrow keys point at the physical direction the divider should
    // move: left widens the drawer in LTR, narrows it in RTL.
    SingleActivator(LogicalKeyboardKey.arrowLeft): _NudgeIntent(-1),
    SingleActivator(LogicalKeyboardKey.arrowRight): _NudgeIntent(1),
  };

  late final _actions = <Type, Action<Intent>>{
    _NudgeIntent: CallbackAction<_NudgeIntent>(
      onInvoke: (intent) {
        // Moving the divider right (+1 intent) shrinks the drawer in
        // LTR (drawer on the right) and widens it in RTL (drawer on
        // the left).
        widget.onNudge(intent.direction * _step * (widget.rtl ? 1 : -1));
        return null;
      },
    ),
  };

  bool _hovered = false;
  bool _dragging = false;

  bool get _highlighted => _hovered || _dragging;

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  void _setDragging(bool value) {
    if (_dragging == value) return;
    setState(() => _dragging = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = widget.color ?? theme.dividerColor;

    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _setDragging(true),
        onHorizontalDragUpdate: (details) => widget.onDragBy(details.delta.dx),
        onHorizontalDragEnd: (_) => _setDragging(false),
        onHorizontalDragCancel: () => _setDragging(false),
        child: Semantics(
          label: 'Resize pane',
          slider: true,
          value: widget.extent.toStringAsFixed(0),
          increasedValue: (widget.extent + _step)
              .clamp(widget.minExtent, widget.maxExtent)
              .toStringAsFixed(0),
          decreasedValue: (widget.extent - _step)
              .clamp(widget.minExtent, widget.maxExtent)
              .toStringAsFixed(0),
          onIncrease: () => widget.onNudge(_step),
          onDecrease: () => widget.onNudge(-_step),
          child: FocusableActionDetector(
            shortcuts: _shortcuts,
            actions: _actions,
            child: SizedBox(
              width: 8,
              child: Center(
                child: Container(
                  width: _highlighted ? 2 : 1,
                  color: _highlighted ? color : color.withAlpha(102),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NudgeIntent extends Intent {
  const new(this.direction);

  /// -1 for left, +1 for right.
  final int direction;
}
