import 'dart:math' as math;

import 'package:eft/src/file_tree.dart';
import 'package:evicons/evicons.dart';
import 'package:material_ui/material_ui.dart';

/// Builds the type icon for a file row. Return null to use the default:
/// an `evicons` folder/file icon resolved from the node's name (folders
/// use their open variant while expanded). A non-null result replaces
/// that icon; folders keep their chevron twisty either way.
///
/// Builders should be pure for a given node: rows are reused while their
/// inputs are unchanged, so a builder that depends on mutable external
/// state may not be re-invoked on every rebuild.
typedef FileIconBuilder = Widget? Function(BuildContext context, FileNode node);

/// Rows of a file tree or of search results, flattened beforehand. Only the
/// rows in view are built, so a large tree opens and scrolls like a small one.
///
/// Folders report taps through [onToggle]; files through [onOpenFile]. A row
/// with no handler for its kind is not pressable.
///
/// Rebuilds are kept to a minimum: theme-derived styles are resolved once
/// for the whole view (not once per row), hovering a row repaints only its
/// background, and a row widget is reused verbatim while its node, position
/// and the view's styles are unchanged. Tap callbacks are dispatched
/// through stable internal handlers, so passing inline closures does not
/// invalidate cached rows; changing [iconBuilder] still does.
class FileTreeView extends StatefulWidget {
  /// Creates a virtualized list of the flattened [rows].
  ///
  /// Folders tap through [onToggle], files through [onOpenFile]. Row
  /// appearance is tuned with [rowExtent], [padding], [hoverColor],
  /// [textStyle], [detailStyle], and [iconBuilder].
  const new({
    required this.rows,
    this.onToggle,
    this.onOpenFile,
    this.iconBuilder,
    this.rowExtent = defaultRowExtent,
    this.padding = const EdgeInsets.all(6),
    this.hoverColor,
    this.textStyle,
    this.detailStyle,
    super.key,
  });

  /// Default height of one row, in logical pixels.
  static const double defaultRowExtent = 28;

  /// The flattened rows to display, from [visibleFileRows] or
  /// [searchFileTree].
  final List<FileTreeRow> rows;

  /// Called with the folder node when a folder row is tapped; null makes
  /// folder rows unpressable.
  final ValueChanged<FileNode>? onToggle;

  /// Called with the file node when a file row is tapped; null makes file
  /// rows unpressable.
  final ValueChanged<FileNode>? onOpenFile;

  /// Builds custom type icons. Defaults to the `evicons` icon resolved from
  /// each node's name; see [FileIconBuilder].
  final FileIconBuilder? iconBuilder;

  /// Height of one row.
  final double rowExtent;

  /// Inset around the whole list.
  final EdgeInsetsGeometry padding;

  /// Row background while hovered. Defaults to a translucent
  /// `secondaryContainer` from the ambient theme.
  final Color? hoverColor;

  /// Style for the file or folder name.
  final TextStyle? textStyle;

  /// Style for the dimmed detail shown after the name (search results).
  final TextStyle? detailStyle;

  @override
  State<FileTreeView> createState() => _FileTreeViewState();
}

/// Cache identity for one rendered row. A path alone is not unique: a file
/// and a folder can share it, and the same file can be rendered as a tree
/// row or a search row (different depth/detail). Keying on all of that
/// keeps simultaneous variants from evicting each other.
typedef _RowCacheKey = ({
  String path,
  bool isDirectory,
  int depth,
  bool expanded,
  String? detail,
  bool pressable,
});

class _CachedRow {
  const new({required this.node, required this.widget});

  final FileNode node;
  final Widget widget;
}

class _FileTreeViewState extends State<FileTreeView> {
  static const _indent = 12.0;

  /// Widest cache of built rows; least-recently-used entries go first.
  static const _maxCachedRows = 4096;

  // Resolved once per theme/props change, shared by every row.
  bool _stylesDirty = true;
  TextStyle? _nameStyle;
  TextStyle? _hiddenNameStyle;
  TextStyle? _detailStyle;
  Color _hoverColor = const Color(0x00000000);
  Color _muted = const Color(0x00000000);

  /// Row widgets by variant, reused while still valid. Insertion order
  /// doubles as the LRU queue (hits re-insert at the end).
  final _rowCache = <_RowCacheKey, _CachedRow>{};

  /// Indent padding grows with depth only, so cache it per depth.
  final _paddingByDepth = <int, EdgeInsetsGeometry>{};

  /// Inputs the cached rows and resolved styles were built from.
  ///
  /// Tap callbacks are not among them: rows call the stable [_toggle] and
  /// [_open] dispatchers below, which read the current widget handlers at
  /// tap time. A parent rebuild that passes a fresh closure therefore
  /// leaves every cached row valid.
  FileIconBuilder? _builtIconBuilder;
  Color? _builtHoverColor;
  TextStyle? _builtTextStyle;
  TextStyle? _builtDetailStyle;
  bool _built = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stylesDirty = true;
  }

  void _resolveStyles() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    _muted = colors.onSurfaceVariant;
    final body = theme.textTheme.bodyMedium;
    _nameStyle =
        widget.textStyle ??
        body?.copyWith(fontSize: 13, height: 1, color: colors.onSurface);
    _hiddenNameStyle =
        widget.textStyle ??
        body?.copyWith(fontSize: 13, height: 1, color: _muted);
    _detailStyle =
        widget.detailStyle ??
        theme.textTheme.bodySmall?.copyWith(
          fontSize: 11,
          height: 1,
          fontFamily: 'monospace',
          color: _muted,
        );
    _hoverColor = widget.hoverColor ?? colors.secondaryContainer.withAlpha(153);
    _stylesDirty = false;
  }

  /// Drops cached rows when anything they captured has changed, and
  /// re-resolves the shared styles when the theme or a style input did.
  ///
  /// Callback identity is deliberately ignored: rows dispatch through
  /// stable tear-offs, so inline closures from a rebuilding parent no
  /// longer flush the cache. A change to [FileTreeView.iconBuilder] does
  /// invalidate it, because the custom icon is baked into the row.
  void _syncInputs() {
    final iconsChanged = _builtIconBuilder != widget.iconBuilder;
    final stylesChanged =
        _builtHoverColor != widget.hoverColor ||
        _builtTextStyle != widget.textStyle ||
        _builtDetailStyle != widget.detailStyle;
    if (!_built || _stylesDirty || iconsChanged || stylesChanged) {
      _rowCache.clear();
    }
    if (_stylesDirty || stylesChanged) _resolveStyles();
    _builtIconBuilder = widget.iconBuilder;
    _builtHoverColor = widget.hoverColor;
    _builtTextStyle = widget.textStyle;
    _builtDetailStyle = widget.detailStyle;
    _built = true;
  }

  /// Stable tap dispatchers handed to every row. They read the current
  /// widget handlers at tap time, so cached rows stay valid across parent
  /// rebuilds regardless of callback identity.
  void _toggle(FileNode node) => widget.onToggle?.call(node);

  void _open(FileNode node) => widget.onOpenFile?.call(node);

  EdgeInsetsGeometry _paddingFor(int depth) => _paddingByDepth.putIfAbsent(
    depth,
    () => EdgeInsetsDirectional.only(start: 6 + depth * _indent, end: 8),
  );

  Widget _rowFor(FileTreeRow row) {
    final node = row.node;
    final pressable =
        (node.isDirectory ? widget.onToggle : widget.onOpenFile) != null;
    final key = (
      path: node.path,
      isDirectory: node.isDirectory,
      depth: row.depth,
      expanded: row.expanded,
      detail: row.detail,
      pressable: pressable,
    );
    final cached = _rowCache[key];
    if (cached != null && identical(cached.node, node)) {
      // Refresh LRU position; returning the identical widget lets the
      // element skip rebuilding this row altogether.
      _rowCache.remove(key);
      _rowCache[key] = cached;
      return cached.widget;
    }

    final built = _FileTreeRow(
      // A path can name both a file and a folder; the kind belongs in
      // the element key so the two never share state.
      key: ValueKey<(String, bool)>((node.path, node.isDirectory)),
      row: row,
      onToggle: widget.onToggle == null ? null : _toggle,
      onOpenFile: widget.onOpenFile == null ? null : _open,
      iconBuilder: widget.iconBuilder,
      nameStyle: node.name.startsWith('.') ? _hiddenNameStyle : _nameStyle,
      detailStyle: _detailStyle,
      hoverColor: _hoverColor,
      muted: _muted,
      padding: _paddingFor(row.depth),
    );
    _rowCache[key] = _CachedRow(node: node, widget: built);
    if (_rowCache.length > _maxCachedRows) {
      _rowCache.remove(_rowCache.keys.first);
    }
    return built;
  }

  @override
  Widget build(BuildContext context) {
    _syncInputs();
    return ListView.builder(
      padding: widget.padding,
      itemExtent: widget.rowExtent,
      itemCount: widget.rows.length,
      // Rows carry only transient hover state; keep-alive wrappers would
      // just add per-item cost while scrolling.
      addAutomaticKeepAlives: false,
      itemBuilder: (context, index) => _rowFor(widget.rows[index]),
    );
  }
}

/// One row. Stateless: tap handling goes through the view's stable
/// dispatchers rather than capturing the caller's current callback, and
/// hover state lives in [_HoverBackground] below.
class _FileTreeRow extends StatelessWidget {
  const new({
    required this.row,
    required this.onToggle,
    required this.onOpenFile,
    required this.iconBuilder,
    required this.nameStyle,
    required this.detailStyle,
    required this.hoverColor,
    required this.muted,
    required this.padding,
    super.key,
  });

  final FileTreeRow row;
  final ValueChanged<FileNode>? onToggle;
  final ValueChanged<FileNode>? onOpenFile;
  final FileIconBuilder? iconBuilder;
  final TextStyle? nameStyle;
  final TextStyle? detailStyle;
  final Color hoverColor;
  final Color muted;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final node = row.node;
    final handler = node.isDirectory ? onToggle : onOpenFile;
    final pressable = handler != null;

    final icon =
        iconBuilder?.call(context, node) ??
        _TypeIcon(
          name: node.name,
          isDirectory: node.isDirectory,
          expanded: row.expanded,
        );

    // Fixed-width slots ([twisty][gap][icon]) keep every row's text at
    // the same offset whether the icon is default or custom.
    final leading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 14,
          child: node.isDirectory
              ? Transform.rotate(
                  angle: row.expanded ? math.pi / 2 : 0,
                  child: Icon(Icons.chevron_right, size: 14, color: muted),
                )
              : null,
        ),
        const SizedBox(width: 2),
        SizedBox.square(dimension: 16, child: Center(child: icon)),
      ],
    );

    return _HoverBackground(
      enabled: pressable,
      hoverColor: hoverColor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: pressable ? () => handler(node) : null,
        child: Semantics(
          button: pressable,
          expanded: node.isDirectory ? row.expanded : null,
          label: node.name,
          child: Padding(
            padding: padding,
            child: Row(
              children: [
                leading,
                const SizedBox(width: 8),
                // One line, so a long detail is cut before the name is.
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: node.name,
                      children: [
                        if (row.detail case final detail?)
                          TextSpan(text: '  $detail', style: detailStyle),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: nameStyle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hover highlight for one row. Only this widget rebuilds on hover; its
/// [child] is the identical instance from the parent's build, so the
/// row's text and icon subtrees are skipped.
class _HoverBackground extends StatefulWidget {
  const new({
    required this.enabled,
    required this.hoverColor,
    required this.child,
  });

  final bool enabled;
  final Color hoverColor;
  final Widget child;

  @override
  State<_HoverBackground> createState() => _HoverBackgroundState();
}

class _HoverBackgroundState extends State<_HoverBackground> {
  static const _borderRadius = BorderRadius.all(Radius.circular(4));

  bool _hovered = false;

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    return MouseRegion(
      onEnter: enabled ? (_) => _setHovered(true) : null,
      onExit: enabled ? (_) => _setHovered(false) : null,
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _hovered && enabled ? widget.hoverColor : null,
          borderRadius: _borderRadius,
        ),
        child: widget.child,
      ),
    );
  }
}

/// The default type icon: the `evicons` icon for the node's name
/// (open folder variant while expanded). The name resolvers run only
/// when the name or expansion changes, not on every rebuild, and
/// `evicons` itself caches decoded icons across the app.
class _TypeIcon extends StatefulWidget {
  const new({
    required this.name,
    required this.isDirectory,
    required this.expanded,
  });

  final String name;
  final bool isDirectory;
  final bool expanded;

  @override
  State<_TypeIcon> createState() => _TypeIconState();
}

class _TypeIconState extends State<_TypeIcon> {
  late AssetBytesLoader _loader;

  AssetBytesLoader _resolve() => widget.isDirectory
      ? directoryToIcon(widget.name, isExpanded: widget.expanded)
      : fileToIcon(widget.name);

  @override
  void initState() {
    super.initState();
    _loader = _resolve();
  }

  @override
  void didUpdateWidget(_TypeIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name ||
        oldWidget.isDirectory != widget.isDirectory ||
        oldWidget.expanded != widget.expanded) {
      _loader = _resolve();
    }
  }

  @override
  Widget build(BuildContext context) => EvIcon(_loader, size: 16);
}
