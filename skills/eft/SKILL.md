---
name: eft
description: >-
  Use the `eft` Flutter package to add a fast, searchable file tree /
  file explorer sidebar to an app: load a directory from disk
  (`loadFileTree`, git-aware), build a tree from your own path list
  (`buildFileTree`), render it customizable (`FileTreeView`,
  `FileTreeDrawer`, `FileTreeSplit`, `visibleFileRows`,
  `searchFileTree`), handle folder expansion, search, custom icons,
  and opening files. Make sure to use this skill whenever the user
  wants a file browser, file tree, explorer sidebar, project file
  picker, or searchable file list in Flutter; mentions eft, efv,
  FileTreeDrawer, FileTreeView, FileTreeSplit, buildFileTree, or
  loadFileTree; or runs into eft layout problems such as unbounded
  height errors, a drawer that doesn't fill the window height, or
  files that won't open from a tree node — even if they don't name
  the package explicitly.
---

# eft — searchable file tree for Flutter

`eft` turns a list of paths (or a directory on disk) into a tree,
renders only the visible rows, and searches thousands of files
without blocking a frame. No state-management package is needed.

- Requirements: Flutter `>=3.47.0`, Dart `^3.14.0` (via its
  `material_ui` dependency).
- Import `package:eft/eft.dart` for everything except the disk
  loader; import `package:eft/io.dart` additionally for
  `loadFileTree()` — that one pulls in `dart:io`, so it is
  desktop/IO only and must never ship in web code (see
  "Web / conditional imports" below).
- The package name is `eft`; older material may still use the previous
  `efv` name. Always use `package:eft/...` imports, never
  `package:efv/...`.

## Install

```bash
flutter pub add eft
# Only if your code imports these directly (icons preload, path
# joining, Material widgets), add them explicitly as well:
flutter pub add material_ui evicons path
```

The examples in this skill import Material widgets from
`package:material_ui/material_ui.dart`, matching this repo's
`example/` app.

## Choose the right piece

| You need | Use |
|---|---|
| Files from a folder on disk (desktop/IO) | `loadFileTree(root)` from `eft/io.dart`, then a drawer |
| Your own paths (API response, sample data, web) | `buildFileTree(paths)`, then a drawer or view |
| Search box + tree, loading/error/empty states handled | `FileTreeDrawer` (recommended default) |
| Tree beside your content, divider draggable to resize | `FileTreeSplit(drawer: ..., child: ...)` |
| Full control of rows, expansion, and search yourself | `FileTreeView` + `visibleFileRows` / `searchFileTree` |

Mental model: `FileTree` has `nodes` (nested, for display) and
`files` (flat, tree order, for searching). A `FileNode` has `name`,
`path`, `isDirectory`, and `children`. Display works on flattened
`FileTreeRow` records produced by `visibleFileRows(nodes, expanded)`;
folders come first, then files, each sorted by name. Taps report
folders through `onToggle` and files through `onOpenFile`.

## Recipe 1: searchable drawer from disk, beside your content

This is the all-in-one setup: a resizable split with the searchable
drawer on the right and your content on the left. Note the toolbar
lives in the child pane (not a Scaffold `appBar`) so the drawer
runs the full height of the window — see "Full-height drawer" below.

```dart
import 'package:eft/eft.dart';
import 'package:eft/io.dart'; // desktop/IO only — breaks web builds
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

class ProjectPage extends StatefulWidget {
  const ProjectPage({super.key, required this.root});

  /// Absolute path of the folder to browse.
  final String root;

  @override
  State<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectPageState extends State<ProjectPage> {
  // Created ONCE, never inside build() — calling loadFileTree() in
  // build() would reload the folder on every rebuild.
  late final Future<FileTree> _tree = loadFileTree(widget.root);

  var _showFiles = true;
  String? _openedPath;

  // node.path is RELATIVE to the root and slash-separated. Join it
  // to the root before opening anything on disk.
  String _diskPath(FileNode node) =>
      p.joinAll([widget.root, ...node.path.split('/')]);

  // Method tear-offs are a fine habit, but inline closures are also
  // safe: tap callbacks dispatch through the view's stable handlers.
  void _openFile(FileNode node) =>
      setState(() => _openedPath = _diskPath(node));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FileTreeSplit(
        drawer: _showFiles
            ? FutureBuilder<FileTree>(
                future: _tree,
                builder: (context, snapshot) => FileTreeDrawer(
                  tree: snapshot.data,
                  isLoading:
                      snapshot.connectionState != ConnectionState.done,
                  error: snapshot.error,
                  onOpenFile: _openFile,
                  action: IconButton(
                    tooltip: 'Hide files',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => setState(() => _showFiles = false),
                  ),
                ),
              )
            : null,
        child: Column(
          children: [
            AppBar(
              title: const Text('Project'),
              actions: [
                IconButton(
                  tooltip: _showFiles ? 'Hide files' : 'Show files',
                  icon: Icon(
                    _showFiles ? Icons.folder_open : Icons.folder,
                  ),
                  onPressed: () =>
                      setState(() => _showFiles = !_showFiles),
                ),
              ],
            ),
            Expanded(
              child: Center(
                child: Text(_openedPath ?? 'Pick a file in the drawer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

Key points:

- The caller owns loading: pass `tree` (null while loading),
  `isLoading`, and `error` through; the drawer shows a spinner,
  your `errorMessage`, an empty message, or the tree accordingly.
- `loadFileTree` is git-aware by default: inside a git repo it runs
  `git ls-files` (respects `.gitignore`, includes untracked files);
  outside a repo or without git it walks the folder, always skipping
  `.git` but *not* `.gitignore`. Pass `useGit: false` to force the walk.
- For very large trees, use `loadFileTreeInIsolate(root)` from
  `eft/io.dart` to run the listing and tree build on a background
  isolate. For small directories, prefer `loadFileTree` — spawning an
  isolate costs more than it saves there.
- Replace `_openFile`'s body with whatever opening a file means in
  your app (editor tab, external app, preview pane) — always via
  the joined `_diskPath(node)`, never `node.path` alone.

## Recipe 2: in-memory paths (no disk, works on web)

```dart
final tree = buildFileTree([
  'README.md',
  'lib/main.dart',
  'lib/src/widgets/card.dart',
]);

FileTreeDrawer(
  tree: tree,
  initialExpanded: const {'lib'}, // folders to open at first
  onOpenFile: (node) => openFile(node.path), // path as given above
)
```

Give the drawer a bounded height — a Scaffold body, an `Expanded`,
or a `SizedBox(height: ...)` (see "Bounded height" below).

### Web / conditional imports

`eft/io.dart` imports `dart:io`, which cannot compile for web.
If one codebase targets web too, hide the loader behind a
conditional import, exactly like `example/lib/load_tree.dart`:

```dart
// load_tree.dart
export 'load_tree_stub.dart'
    if (dart.library.io) 'load_tree_io.dart'
    show loadExampleTree;

// load_tree_io.dart — desktop/IO
Future<FileTree> loadExampleTree() => loadFileTree(someRoot);

// load_tree_stub.dart — web: no filesystem, show sample paths
Future<FileTree> loadExampleTree() async => buildFileTree(['lib/main.dart']);
```

## Recipe 3: DIY rows with FileTreeView

Use this when the drawer doesn't fit your design. You own the
expansion set and (optionally) search:

```dart
class _TreePageState extends State<TreePage> {
  var _expanded = <String>{};
  FileNode? _opened;

  // Always assign a NEW set — mutating _expanded in place is not
  // detected and the tree will not refresh.
  void _toggle(FileNode node) => setState(
    () => _expanded = _expanded.contains(node.path)
        ? _expanded.difference({node.path})
        : _expanded.union({node.path}),
  );

  void _open(FileNode node) => setState(() => _opened = node);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Expanded(
        child: FileTreeView(
          rows: visibleFileRows(widget.tree.nodes, _expanded),
          onToggle: _toggle, // tear-off: stable across rebuilds
          onOpenFile: _open,
        ),
      ),
    );
  }
}
```

For your own search box, call
`await searchFileTree(tree.files, query, cancelled: () => stale)`
— it is case-insensitive substring matching (literal text, not
regex or fuzzy), name matches rank before folder matches, results
cap at `limit` (default 200), and the scan yields periodically so
huge file lists don't block a frame. Debounce keystrokes and drop
stale results with a generation counter (that's what
`FileTreeDrawer` already does internally, so prefer the drawer
unless you need custom search UI).

## Customizing

### FileTreeDrawer

| Parameter | Purpose |
|---|---|
| `tree`, `isLoading`, `error`, `loadingWidget` | Loading states; `errorMessage` shows when `tree` is null and `error` is non-null |
| `onOpenFile` | Required; called with the tapped file node |
| `action` | Widget at the end of the search row (e.g. a hide button) |
| `initialExpanded` | Folders open at first, uncontrolled mode (default) |
| `expanded` + `onExpandedChanged` | Controlled mode: you own the set; the drawer reports each toggle with a new set — assign it |
| `iconBuilder` | Custom row icons (below) |
| `searchHintText`, `emptyMessage`, `noMatchesMessage`, `errorMessage` | All user-visible strings |
| `backgroundColor`, `decoration` | Pane background; search field decoration (defaults to borderless) |

Uncontrolled mode is the default: pass nothing and expansion is
kept internally, seeded by `initialExpanded`. Switching to
controlled mode mid-flight is fine — pass `expanded` and handle
`onExpandedChanged`.

### FileTreeView

`rowExtent` (default 28), `padding` (default 6 on all sides),
`hoverColor`, `textStyle`, `detailStyle` (the dimmed folder detail
shown after names in search results). A row with no handler for
its kind (`onToggle` for folders / `onOpenFile` for files) is
simply not pressable.

### Icons

Default icons come from `evicons`, resolved by file/folder name
(folders use their open variant while expanded). To warm them so
they paint in the first frame, preload once the tree is available:

```dart
final tree = await loadFileTree(root);
await preloadFileTreeIcons(tree); // every distinct icon, both folder states
```

For rows without a whole tree, `preloadFileIcons(nodes)` takes any
node iterable (for example `[for (final row in visibleFileRows(...))
row.node]`). It is also fine to fire and forget (`unawaited(...)`).
The five generic icons can be warmed even earlier, before `runApp`:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EvIconCache.instance.preload(EvIconCache.common);
  runApp(const App());
}
```

`iconBuilder: (context, node) => ...` overrides the type icon
(return `null` for the default; folders keep their chevron either
way). Keep the builder stable: rows are reused while inputs are
unchanged, and a new builder identity rebuilds them. Builders must be
pure for a given node.

## Layout rules that bite everyone

### Bounded height (and width)

`FileTreeDrawer`, `FileTreeView` (a scrollable list), and
`FileTreeSplit` must receive finite constraints. Concretely, put
them in a Scaffold `body`, an `Expanded`, or a `SizedBox` with an
explicit height. Putting them directly in a `Column` without
`Expanded`, or in a vertical `SingleChildScrollView`, produces
"unbounded height" layout errors. In a `Row`, stretch them
(`crossAxisAlignment: CrossAxisAlignment.stretch`) or give an
explicit height.

### Full-height drawer

`FileTreeSplit` fills the height its parent bounds — but a
Scaffold `appBar` bounds the body *below* the app bar, so a drawer
in the body leaves the app-bar-height strip across the top of the
window. If the drawer should run from the very top edge to the
bottom, don't use a Scaffold `appBar`: put the toolbar `AppBar`
inside the split's child pane instead, as in Recipe 1. Within a
normal body slot, the drawer already fills whatever height the
body is given.

### FileTreeSplit specifics

- The drawer sits to the **right** of `child` in LTR (left in
  RTL). For a left sidebar in an LTR app, compose your own `Row`
  instead of using the split.
- Defaults: `initialDrawerExtent` 280, `minChildExtent` 280,
  `minDrawerExtent` 200 (narrowest sensible total: 480). Below
  that total the panes are built at their minimums and clipped at
  the far end — by design, no crash.
- `drawer: null` hides the drawer entirely, and the child's state
  is preserved across hide/show and divider drags. The split keeps
  the same size either way in a bounded parent.
- Dragging/resizing never rebuilds the panes, so keep pane
  widgets stable and avoid heavy work in their `build` methods.
- `dividerColor` and `onDrawerExtentChanged` customize the divider.

### Paths

- Inputs to `buildFileTree` are slash-separated **relative** paths:
  `'lib/src/app.dart'`. Don't use leading slashes, trailing
  slashes, or `.`/`..` segments, and normalize Windows `\` to `/`
  first (splitting is POSIX-style).
- `node.path` is that same relative, slash-separated path —
  relative to the loaded root for disk trees. Join it to the root
  before touching the filesystem.
- Dotfiles are shown (dimmed), not hidden. `.git` is skipped by
  the disk loader only.

### Performance habits (cheap to keep, painful to add later)

- Store load futures in state (`late final`), never create them
  in `build()`.
- Tap callbacks are dispatched through stable internal handlers, so
  inline `onOpenFile`/`onToggle` closures no longer invalidate cached
  rows. Keep `iconBuilder` stable (a new builder identity rebuilds
  rows) and return pure widgets from it.
- Expansion sets and trees are compared by identity: assign a new
  set/tree instance to refresh; in-place mutation is invisible.
- `FileTreeDrawer` requires a `MaterialApp` ancestor (theme, text
  field). `FileTreeView` styles also come from the ambient theme.

## Helping a user integrate eft (workflow)

1. Ask or infer: files on disk or in-memory? Web included?
   Drawer-only in a sidebar, or split beside an editor pane?
   What does opening a file do (editor tab, preview, external app)?
2. Check their `pubspec.yaml` and existing imports first; reuse
   their Material flavour (`material_ui` here) instead of mixing.
3. Pick the smallest recipe above, write the integration in their
   code style, keeping the load future in state and `iconBuilder`
   stable (tap callbacks may be inline closures).
4. Verify: `flutter analyze`, then run the app (or
   `flutter test`) and exercise expand/collapse, search (wait for
   the 80 ms debounce in tests — pump ≥100 ms after entering
   text), opening a file, and resizing/hiding the drawer.
5. Report what changed and which knobs (messages, icons, extents,
   controlled expansion) they can adjust.

For widget tests, wrap the drawer like this and drive the search
field directly:

```dart
MaterialApp(
  home: Scaffold(
    body: SizedBox(
      width: 320,
      child: FileTreeDrawer(tree: tree, onOpenFile: (n) {}),
    ),
  ),
)
// tester.enterText(find.byType(TextField), 'home');
// await tester.pump(const Duration(milliseconds: 100)); // debounce
```

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| "unbounded height" / flex errors | Drawer/view/split given infinite height | Wrap in `Expanded`, Scaffold body slot, or explicit-height `SizedBox`; stretch inside a `Row` |
| Strip of window above the drawer | Scaffold `appBar` caps the body | Move the toolbar into the child pane (Recipe 1) |
| Spinner forever / empty instead of tree | `tree` still null; future never completed or error swallowed | Pass `snapshot.error` through; check the root path exists |
| Opened file not found | Used `node.path` as a disk path | Join the root and split on `/` (Recipe 1 `_diskPath`) |
| Web build fails on `dart:io` | `eft/io.dart` imported unconditionally | Conditional import with a `buildFileTree` stub (above) |
| Expanding/collapsing does nothing | Expanded set mutated in place, or same tree instance reused | Assign a new set (`union`/`difference`); rebuild the `FileTree` for new data |
| Search results laggy/empty while typing | 80 ms debounce; literal substring matching | Wait out the debounce; query is not regex/fuzzy |
| Icons pop in on first frame | Async icon decode | `preloadFileTreeIcons(tree)` once the tree loads (or `EvIconCache.instance.preload(EvIconCache.common)` in `main()`) |
| Tree ignores `.gitignore` | Loader fell back to directory walk (not a git repo, no git, or `useGit: false`) | Run inside a git repo with git available, or filter paths yourself before `buildFileTree` |
| Drawer clipped on narrow windows | Minimums total 480px by default | Lower `minChildExtent`/`minDrawerExtent`, or accept the designed clipping |
| Drawer on the wrong side | Split puts it on the right (LTR) | Compose a custom `Row` for a left sidebar |

## API quick reference

From `package:eft/eft.dart`: `buildFileTree`, `visibleFileRows`,
`searchFileTree`, `preloadFileIcons`, `preloadFileTreeIcons`,
`FileTree`, `FileNode`, `FileTreeRow`, `FileTreeView`, `FileTreeDrawer`,
`FileTreeSplit`, `FileIconBuilder`.

From `package:eft/io.dart` (IO only): `loadFileTree(root,
{useGit = true})`, `loadFileTreeInIsolate(root, {useGit = true})`,
`gitFilePaths(root)`, `listFilePaths(root)`.

The runnable `example/` app in this repo is the reference
integration — when in doubt, mirror it.
