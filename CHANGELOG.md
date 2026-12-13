## 0.2.0

- Renamed the package from `efv` to `eft`: import `package:eft/eft.dart`
  (and `package:eft/io.dart`) instead of `package:efv/...`.
- Default row icons now come from `evicons` (`fileToIcon` /
  `directoryToIcon` resolved by name; folders use their open variant
  while expanded, after the chevron twisty) instead of Material icons,
  and the drawer's search icon is `evicons` too. `FileIconBuilder`
  still overrides the type icon; folders keep their twisty.
- Performance: theme styles are resolved once per view instead of per
  row, hovering a row no longer rebuilds it, unchanged rows are reused
  when the parent rebuilds, the drawer memoizes its flattened rows,
  split-pane drags no longer rebuild the panes or the divider's
  shortcuts, `searchFileTree` uses a faster lowercased substring scan,
  and `listFilePaths` prunes `.git` during the walk instead of listing
  it only to discard the results.

## 0.1.0

- Initial release: `buildFileTree`, `visibleFileRows`, `searchFileTree`,
  `FileTreeView`, `FileTreeDrawer`, `FileTreeSplit`, and the git-aware
  `loadFileTree` in `package:eft/io.dart`.
