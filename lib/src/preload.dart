import 'package:eft/src/file_tree.dart';
import 'package:evicons/evicons.dart';

/// Resolves and decodes the icons for [nodes] ahead of time.
///
/// Default row icons are `evicons` resolved from the node's name. Without
/// preloading, an [EvIcon] on a row that scrolls into view decodes
/// asynchronously and paints an empty box for a frame first. Pass the
/// nodes about to be shown — `tree.files`, the nodes of the rows from
/// [visibleFileRows], or a whole tree via [preloadFileTreeIcons] — and
/// every distinct icon they use is decoded once into the shared
/// [EvIconCache] before it is needed. Folders contribute both their
/// collapsed and expanded variants.
///
/// Returns once every distinct icon is decoded, so callers can await it
/// before the first frame; it is also fine to fire and forget.
Future<void> preloadFileIcons(Iterable<FileNode> nodes) {
  final loaders = <AssetBytesLoader>{};
  for (final node in nodes) {
    if (node.isDirectory) {
      loaders
        ..add(directoryToIcon(node.name))
        ..add(directoryToIcon(node.name, isExpanded: true));
    } else {
      loaders.add(fileToIcon(node.name));
    }
  }
  return EvIconCache.instance.preload(loaders);
}

/// Preloads the icons for every file and folder in [tree].
///
/// Useful right after [buildFileTree] (or the disk loader) so expanding a
/// folder or scrolling to new rows never waits on an icon decode. The
/// walk is iterative, so very deep trees do not grow the stack.
///
/// On very large trees, prefer [preloadFileIcons] with just the nodes
/// about to be shown: the cache keeps a bounded number of decoded icons,
/// so warming thousands at once can evict the ones the first screen
/// needs.
Future<void> preloadFileTreeIcons(FileTree tree) {
  return preloadFileIcons(_allNodes(tree.nodes));
}

Iterable<FileNode> _allNodes(List<FileNode> roots) sync* {
  final pending = [...roots];
  while (pending.isNotEmpty) {
    final node = pending.removeLast();
    yield node;
    if (node.isDirectory) pending.addAll(node.children);
  }
}
