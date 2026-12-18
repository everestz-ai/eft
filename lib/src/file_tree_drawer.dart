import 'dart:async';

import 'package:eft/src/file_tree.dart';
import 'package:eft/src/file_tree_view.dart';
import 'package:evicons/evicons.dart';
import 'package:material_ui/material_ui.dart';

/// A searchable file tree pane: a search field over a [FileTreeView].
///
/// The caller owns loading — pass [tree] once it is built, [isLoading] while
/// work is in flight, and a non-null [error] if loading failed. Folder
/// expansion is kept internally unless [expanded] is given (controlled
/// mode), in which case [onExpandedChanged] reports every toggle.
///
/// Searching is debounced and cancellable, and ranks name matches before
/// folder matches (see [searchFileTree]). Requires a [MaterialApp] ancestor
/// for its text field.
class FileTreeDrawer extends StatefulWidget {
  /// Creates a searchable drawer that opens files through [onOpenFile].
  ///
  /// The tree starts from [initialExpanded] and is otherwise uncontrolled
  /// unless [expanded] is given; see the class documentation for loading
  /// and search behavior.
  const new({
    required this.onOpenFile,
    this.tree,
    this.isLoading = false,
    this.error,
    this.action,
    this.expanded,
    this.onExpandedChanged,
    this.initialExpanded = const {},
    this.iconBuilder,
    this.searchHintText = 'Search',
    this.emptyMessage = 'No files to show.',
    this.noMatchesMessage = 'No matching files.',
    this.errorMessage = 'Could not list the files.',
    this.loadingWidget,
    this.backgroundColor,
    this.decoration,
    super.key,
  });

  /// The tree to show; null while loading or after an [error].
  final FileTree? tree;

  /// Whether the caller is loading the tree; pass true while work is in
  /// flight.
  final bool isLoading;

  /// Non-null (with a null [tree]) shows [errorMessage] instead of loading.
  final Object? error;

  /// Called with the node of the file clicked.
  final ValueChanged<FileNode> onOpenFile;

  /// Shown at the end of the search row, such as the drawer's own toggle.
  final Widget? action;

  /// Controlled set of expanded folder paths. Null keeps expansion internal.
  final Set<String>? expanded;

  /// Reports toggles in controlled mode.
  final ValueChanged<Set<String>>? onExpandedChanged;

  /// Expanded folders to start with when uncontrolled.
  final Set<String> initialExpanded;

  /// Builds a file row's type icon; null uses the `evicons` default.
  /// See [FileIconBuilder] for the reuse expectations.
  final FileIconBuilder? iconBuilder;

  /// Hint shown in the search field while it is empty.
  final String searchHintText;

  /// Shown when [tree] is loaded and contains no files.
  final String emptyMessage;

  /// Shown when a search returns no matches.
  final String noMatchesMessage;

  /// Shown instead of [loadingWidget] when [error] is non-null.
  final String errorMessage;

  /// Shown in place of the tree while [tree] is null and there is no error.
  final Widget? loadingWidget;

  /// Background of the whole pane. Defaults to the theme's
  /// `surfaceContainerLow`.
  final Color? backgroundColor;

  /// Decoration for the search field; defaults to a borderless hint.
  final InputDecoration? decoration;

  @override
  State<FileTreeDrawer> createState() => _FileTreeDrawerState();
}

class _FileTreeDrawerState extends State<FileTreeDrawer> {
  final _query = TextEditingController();
  Timer? _debounce;
  var _generation = 0;

  late var _expanded = Set<String>.of(widget.initialExpanded);

  /// Search results; null while the query is empty.
  List<FileTreeRow>? _matches;

  /// Flattened rows for [_memoTree]/[_memoExpanded], so unrelated
  /// rebuilds (typing, parent rebuilds) reuse the identical list
  /// instead of recomputing and re-creating every row record. Like the
  /// tree check below, this keys on identity: swapping in a new tree or
  /// a new expanded set (the usual controlled-mode toggle) recomputes,
  /// while mutating a set in place does not — pass a fresh set instead.
  List<FileTreeRow>? _visibleRows;
  FileTree? _memoTree;
  Set<String>? _memoExpanded;

  // Theme-derived styles and the search decoration, resolved once per
  // theme/props change instead of on every build.
  bool _stylesDirty = true;
  TextStyle? _text;
  TextStyle? _mutedText;
  TextStyle? _fieldStyle;
  TextStyle? _hintStyle;
  InputDecoration? _searchDecoration;
  String? _builtHint;
  InputDecoration? _builtDecorationOverride;

  Set<String> get _effectiveExpanded => widget.expanded ?? _expanded;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stylesDirty = true;
  }

  @override
  void didUpdateWidget(FileTreeDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.tree, widget.tree)) {
      // Results were computed against the old tree.
      _generation++;
      _debounce?.cancel();
      _matches = null;
      _visibleRows = null;
      _memoTree = null;
      _memoExpanded = null;
    }
  }

  void _resolveStyles() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    _text = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    _mutedText = _text?.copyWith(color: colors.onSurfaceVariant);
    _fieldStyle = _text?.copyWith(color: colors.onSurface);
    _hintStyle = _text?.copyWith(color: colors.onSurfaceVariant);
    _searchDecoration = null;
    _stylesDirty = false;
  }

  InputDecoration _decoration() {
    final override = widget.decoration;
    if (_searchDecoration != null &&
        _builtHint == widget.searchHintText &&
        identical(_builtDecorationOverride, override)) {
      return _searchDecoration!;
    }
    _builtHint = widget.searchHintText;
    _builtDecorationOverride = override;
    _searchDecoration =
        override ??
        InputDecoration(
          hintText: widget.searchHintText,
          hintStyle: _hintStyle,
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
        );
    return _searchDecoration!;
  }

  List<FileTreeRow> _rowsFor(FileTree tree) {
    final expanded = _effectiveExpanded;
    final rows = _visibleRows;
    if (rows != null &&
        identical(_memoTree, tree) &&
        identical(_memoExpanded, expanded)) {
      return rows;
    }
    final computed = visibleFileRows(tree.nodes, expanded);
    _visibleRows = computed;
    _memoTree = tree;
    _memoExpanded = expanded;
    return computed;
  }

  void _toggle(FileNode folder) {
    final current = _effectiveExpanded;
    final next = current.contains(folder.path)
        ? current.difference({folder.path})
        : current.union({folder.path});
    if (widget.expanded == null) setState(() => _expanded = next);
    widget.onExpandedChanged?.call(next);
  }

  void _search(String text) {
    _debounce?.cancel();
    final generation = ++_generation;
    final query = text.trim();
    if (query.isEmpty) {
      if (_matches != null) setState(() => _matches = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 80), () async {
      final matches = await searchFileTree(
        widget.tree?.files ?? const [],
        query,
        cancelled: () => !mounted || generation != _generation,
      );
      if (mounted && generation == _generation) {
        setState(() => _matches = matches);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_stylesDirty) _resolveStyles();
    final colors = Theme.of(context).colorScheme;
    final tree = widget.tree;

    final Widget body;
    if (tree == null && widget.error != null) {
      body = _note(widget.errorMessage, _mutedText);
    } else if (tree == null) {
      body = Center(
        child: widget.loadingWidget ?? const CircularProgressIndicator(),
      );
    } else if (tree.files.isEmpty) {
      body = _note(widget.emptyMessage, _mutedText);
    } else if (_matches case final matches?) {
      body = matches.isEmpty
          ? _note(widget.noMatchesMessage, _mutedText)
          : FileTreeView(
              rows: matches,
              onToggle: _toggle,
              onOpenFile: widget.onOpenFile,
              iconBuilder: widget.iconBuilder,
            );
    } else {
      body = FileTreeView(
        rows: _rowsFor(tree),
        onToggle: _toggle,
        onOpenFile: widget.onOpenFile,
        iconBuilder: widget.iconBuilder,
      );
    }

    return ColoredBox(
      color: widget.backgroundColor ?? colors.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: SizedBox(
              height: 40,
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: 12,
                  end: widget.action == null ? 12 : 6,
                ),
                child: Row(
                  children: [
                    const EvIcon(MaterialIcons.search, size: 14),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _query,
                        onChanged: _search,
                        style: _fieldStyle,
                        cursorColor: colors.onSurface,
                        decoration: _decoration(),
                      ),
                    ),
                    ?widget.action,
                  ],
                ),
              ),
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _note(String message, TextStyle? style) => Padding(
    padding: const EdgeInsets.all(16),
    child: Text(message, style: style),
  );
}
