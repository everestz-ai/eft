# eft

A fast, searchable file tree for Flutter.

`eft` turns a list of paths into a tree, renders only the rows in view,
and searches thousands of files without blocking a frame. Built for
speed: styles are resolved once per view rather than per row, hovering
or resizing never rebuilds the tree's content, and rows are reused
while their inputs are unchanged. Icons come from
[`evicons`](https://pub.dev/packages/evicons) — the Material Icon Theme
file/folder icons, resolved by name and decoded once into a shared
cache — Material widgets via `material_ui`, and `path`. No
state-management package required, and it comes with an optional
git-aware loader for listing a directory.

![eft searchable file tree in action](assets/eft.gif)

```dart
import 'package:eft/eft.dart';
import 'package:eft/io.dart'; // desktop/io only: loadFileTree()

// All-in-one: search field + tree, state handled for you.
FileTreeSplit(
  drawer: FutureBuilder<FileTree>(
    future: loadFileTree('/path/to/project'),
    builder: (context, snapshot) => FileTreeDrawer(
      tree: snapshot.data,
      isLoading: snapshot.connectionState != ConnectionState.done,
      error: snapshot.error,
      onOpenFile: (file) => openFile(file.path),
    ),
  ),
  child: YourContent(),
)
```

Without the filesystem, build the tree from any path list and render
rows yourself:

```dart
final tree = buildFileTree(['lib/main.dart', 'README.md']);
final rows = visibleFileRows(tree.nodes, {'lib'}); // expanded folders

FileTreeView(
  rows: rows,
  onToggle: (folder) => toggle(folder.path),
  onOpenFile: (file) => openFile(file.path),
  // Optional: defaults are the evicons folder/file icon for the name
  // (folders show their open variant while expanded).
  iconBuilder: (context, node) => node.isDirectory
      ? null
      : MyIcon.forFile(node.name),
);
```

## Pieces

- **`buildFileTree(paths)`** — groups slash-separated paths into folders
  (first) and files, each sorted. The result carries both the nested
  `nodes` and a flat `files` list in tree order.
- **`visibleFileRows(nodes, expanded)`** — flattens the tree to the rows
  on screen given the set of expanded folder paths.
- **`searchFileTree(files, query)`** — case-insensitive search; name
  matches rank before folder matches. It yields every few thousand files
  and can be cancelled, so a large tree never holds up a frame.
- **`FileTreeView`** — virtualized rows (`ListView.builder`, fixed row
  extent). Folders report taps via `onToggle`, files via `onOpenFile`;
  type icons default to the matching `evicons` icon and are
  customizable through `iconBuilder`. Warm the icons your first screen
  shows with `EvIconCache.instance.preload(EvIconCache.common)` before
  `runApp` so they paint in their first frame instead of popping in.
- **`FileTreeDrawer`** — the searchable pane: debounced search field,
  loading/error/empty states, and internal or controlled expansion.
- **`FileTreeSplit`** — `child` with a `drawer` beside it behind a
  draggable divider. The drawer width clamps at configurable minimums,
  survives window resizes, clips gracefully when space runs out, and the
  child's state is preserved while the drawer opens and closes.
- **`package:eft/io.dart`** — `loadFileTree(root)` lists a directory via
  `git ls-files` (respecting `.gitignore`), falling back to a recursive
  walk that skips `.git`. Imported separately so the widgets stay
  usable on the web.

See [`example/`](example) for a runnable demo — including the split —
on desktop and web.

## Requirements

Flutter `>=3.47.0` with Dart `^3.14.0` (via `material_ui`).
