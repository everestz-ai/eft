import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// One file or folder in a [FileTree].
@immutable
class FileNode {
  /// Creates a node for [name] at slash-separated relative [path].
  ///
  /// A folder has [isDirectory] true and its [children] in display order;
  /// a file has no children.
  const new({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.children = const [],
  });

  /// The file or folder name, without any path separators.
  final String name;

  /// Slash-separated, relative to the tree's root.
  final String path;

  /// Whether this node is a folder.
  final bool isDirectory;

  /// This folder's entries, folders first then files, each sorted by name.
  /// Empty for a file.
  final List<FileNode> children;

  @override
  bool operator ==(Object other) =>
      other is FileNode &&
      other.name == name &&
      other.path == path &&
      other.isDirectory == isDirectory &&
      _childrenEqual(other.children, children);

  static bool _childrenEqual(List<FileNode> a, List<FileNode> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(name, path, isDirectory, Object.hashAll(children));

  @override
  String toString() => 'FileNode($path${isDirectory ? '/' : ''})';
}

/// A tree of files, and every file in tree order for searching.
class FileTree {
  /// Creates a tree from its root [nodes] and flat [files] list.
  ///
  /// Most callers use [buildFileTree], which fills both in tree order.
  const new({required this.nodes, required this.files});

  /// An empty tree, for when there is nothing to show yet.
  const new empty() : nodes = const [], files = const [];

  /// The root folders and files, in display order.
  final List<FileNode> nodes;

  /// Every file in the tree, in tree order.
  final List<FileNode> files;
}

/// Lowercased search text for one [FileTree.files] list, built once and
/// reused by [searchFileTree]. Keyed by list identity with an [Expando],
/// so a new tree (the normal refresh signal) gets a fresh index without
/// threading one through the public API.
final _searchIndexes = Expando<_SearchIndex>('file tree search index');

class _SearchIndex {
  new(List<FileNode> files)
    : names = [
        for (final file in files) file.name.toLowerCase(),
      ],
      paths = [
        for (final file in files) file.path.toLowerCase(),
      ];

  final List<String> names;
  final List<String> paths;
}

_SearchIndex _searchIndexFor(List<FileNode> files) {
  final cached = _searchIndexes[files];
  if (cached != null && cached.names.length == files.length) return cached;
  final index = _SearchIndex(files);
  _searchIndexes[files] = index;
  return index;
}

/// One row of a flattened tree; `detail` is shown dimmed after the name.
typedef FileTreeRow = ({
  FileNode node,
  int depth,
  bool expanded,
  String? detail,
});

/// Groups slash-separated [paths] into a tree. Folders come first, then
/// files, each sorted by name.
FileTree buildFileTree(Iterable<String> paths) {
  final root = _Folder();
  for (final path in paths) {
    final segments = _splitPath(path);
    var folder = root;
    for (var i = 0; i < segments.length - 1; i++) {
      folder = folder.folders.putIfAbsent(segments[i], _Folder.new);
    }
    folder.files.add(segments.last);
  }
  final files = <FileNode>[];
  final nodes = root.nodes('', files);
  return FileTree(
    nodes: List.unmodifiable(nodes),
    files: List.unmodifiable(files),
  );
}

/// `p.posix.split` for the documented relative-path inputs, without its
/// per-segment bookkeeping. Absolute and empty paths keep the package
/// implementation's exact behavior; duplicate slashes collapse and a
/// trailing slash adds nothing, matching `posix.split`.
List<String> _splitPath(String path) {
  if (path.isEmpty || path.startsWith('/')) return p.posix.split(path);
  final segments = <String>[];
  var start = 0;
  while (start < path.length) {
    final slash = path.indexOf('/', start);
    if (slash < 0) {
      segments.add(path.substring(start));
      break;
    }
    if (slash > start) segments.add(path.substring(start, slash));
    start = slash + 1;
  }
  return segments;
}

/// [nodes] in display order, descending only into [expanded] folders.
List<FileTreeRow> visibleFileRows(List<FileNode> nodes, Set<String> expanded) {
  final rows = <FileTreeRow>[];
  void visit(List<FileNode> nodes, int depth) {
    for (final node in nodes) {
      final open = node.isDirectory && expanded.contains(node.path);
      rows.add((node: node, depth: depth, expanded: open, detail: null));
      if (open) visit(node.children, depth + 1);
    }
  }

  visit(nodes, 0);
  return rows;
}

/// [files] matching [query] case-insensitively: name matches first, then
/// matches in the folder, at most [limit] in all. Yields every few thousand
/// files, so a large tree never holds up a frame, and gives up once
/// [cancelled] returns true.
///
/// Lowercased names/paths are indexed once per [files] list identity;
/// pass a fresh list (a new [FileTree]) to refresh the index.
Future<List<FileTreeRow>> searchFileTree(
  List<FileNode> files,
  String query, {
  int limit = 200,
  bool Function()? cancelled,
}) async {
  const slice = 4000;
  // Lowercased substring search beats a case-insensitive RegExp here:
  // the query is a literal, so `contains` is both simpler and measurably
  // faster over tens of thousands of files. The lowercasing itself is
  // paid once per tree by the index, not once per query.
  final needle = query.toLowerCase();
  final index = _searchIndexFor(files);
  final byName = <FileNode>[];
  final byFolder = <FileNode>[];
  var untilYield = slice;
  for (var i = 0; i < files.length && byName.length < limit; i++) {
    if (--untilYield == 0) {
      untilYield = slice;
      await Future<void>.delayed(Duration.zero);
      if (cancelled?.call() ?? false) return const [];
    }
    final file = files[i];
    if (index.names[i].contains(needle)) {
      byName.add(file);
    } else if (byFolder.length < limit && index.paths[i].contains(needle)) {
      byFolder.add(file);
    }
  }
  Iterable<FileNode> ranked() sync* {
    yield* byName;
    yield* byFolder;
  }

  return [
    for (final file in ranked().take(limit))
      (
        node: file,
        depth: 0,
        expanded: false,
        detail: switch (p.posix.dirname(file.path)) {
          '.' => null,
          final folder => folder,
        },
      ),
  ];
}

class _Folder {
  final folders = <String, _Folder>{};
  final files = <String>{};

  /// This folder's entries, adding each file to [all] in tree order.
  List<FileNode> nodes(String prefix, List<FileNode> all) {
    final directories = folders.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final children = [
      for (final MapEntry(key: name, value: folder) in directories)
        FileNode(
          name: name,
          path: '$prefix$name',
          isDirectory: true,
          children: List.unmodifiable(folder.nodes('$prefix$name/', all)),
        ),
    ];
    for (final name in files.toList()..sort()) {
      final file = FileNode(
        name: name,
        path: '$prefix$name',
        isDirectory: false,
      );
      children.add(file);
      all.add(file);
    }
    return children;
  }
}
