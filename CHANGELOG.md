## 0.1.1

- File tree with lazy rendering

## 0.1.0

- Initial release of `eft`: `buildFileTree`, `visibleFileRows`,
  `searchFileTree`, `FileTreeView`, `FileTreeDrawer`, `FileTreeSplit`,
  and the git-aware `loadFileTree` in `package:eft/io.dart`.
- Imports use `package:eft/eft.dart` and `package:eft/io.dart`; older
  `efv` package imports should be updated to `eft`.
- Default row icons come from `evicons` (`fileToIcon` /
  `directoryToIcon` resolved by name; folders use their open variant
  while expanded), and the drawer's search icon uses `evicons` too.
  `FileIconBuilder` still overrides the type icon, and folders keep
  their chevron.
- Added `preloadFileIcons` and `preloadFileTreeIcons` to decode the
  icons a set of nodes or a whole tree will use before they paint.
- Added `loadFileTreeInIsolate` for listing a directory and building
  its tree on a background isolate.
- Performance: theme styles resolve once per view, hovering does not
  rebuild rows, unchanged rows are reused across parent rebuilds, the
  drawer memoizes flattened rows, split-pane drags avoid rebuilding
  panes, `searchFileTree` reuses a per-tree lowercase index, and
  `listFilePaths` prunes `.git` while walking.
- Inline tap closures no longer invalidate cached rows, and the row
  cache distinguishes files/folders and tree/search variants that
  share a path.
