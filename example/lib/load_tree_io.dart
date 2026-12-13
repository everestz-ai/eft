import 'dart:io';

import 'package:eft/eft.dart';
import 'package:eft/io.dart';
import 'package:path/path.dart' as p;

/// Lists the package this example lives in (or [EFT_EXAMPLE_ROOT], or the
/// current directory) with the git-aware loader.
Future<FileTree> loadExampleTree() async {
  final candidates = [
    Platform.environment['EFT_EXAMPLE_ROOT'],
    Directory.current.path,
    Directory.current.parent.path,
  ].nonNulls;
  for (final root in candidates) {
    if (File(p.join(root, 'pubspec.yaml')).existsSync() &&
        Directory(p.join(root, 'lib')).existsSync()) {
      return loadFileTree(root);
    }
  }
  return loadFileTree(Directory.current.path);
}
