/// A fast, searchable file tree for Flutter.
///
/// Build a [FileTree] from a list of paths with [buildFileTree], render
/// the visible rows with [FileTreeView], or drop in the batteries-included
/// [FileTreeDrawer] pane with search. [FileTreeSplit] puts the drawer
/// beside your content behind a draggable divider.
///
/// For loading a tree from disk (git-aware), import
/// `package:eft/io.dart` instead — it pulls in `dart:io`.
library;

import 'package:eft/src/file_tree.dart' show FileTree, buildFileTree;
import 'package:eft/src/file_tree_drawer.dart' show FileTreeDrawer;
import 'package:eft/src/file_tree_split.dart' show FileTreeSplit;
import 'package:eft/src/file_tree_view.dart' show FileTreeView;

export 'src/file_tree.dart';
export 'src/file_tree_drawer.dart';
export 'src/file_tree_split.dart';
export 'src/file_tree_view.dart';
export 'src/preload.dart';
