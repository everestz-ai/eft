/// Loading a [FileTree] from disk.
///
/// This library imports `dart:io`, so import it explicitly
/// (`import 'package:eft/io.dart';`) instead of through the main
/// `package:eft/eft.dart` export, keeping the widgets usable on the web.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:eft/src/file_tree.dart';
import 'package:path/path.dart' as p;

/// Lists the files under [root] and builds their [FileTree].
///
/// With [useGit] (the default) the list comes from
/// `git ls-files -z --cached --others --exclude-standard`, so everything
/// `.gitignore` hides stays hidden. Outside a repository, without git, or
/// with [useGit] false, [root] is walked directly; `.git` is always skipped.
///
/// Paths are slash-separated and relative to [root]. For very large trees,
/// call this from a background isolate (`compute`/`Isolate.run`).
Future<FileTree> loadFileTree(String root, {bool useGit = true}) async {
  final entries = useGit
      ? await gitFilePaths(root) ?? await listFilePaths(root)
      : await listFilePaths(root);
  return buildFileTree(entries);
}

/// [loadFileTree] on a background isolate.
///
/// Listing a large directory and building its tree are both CPU/IO work
/// that can otherwise span several frames. This runs the whole load off
/// the calling isolate and sends back the finished [FileTree]. For small
/// directories the isolate spawn costs more than it saves, so prefer
/// [loadFileTree] there.
Future<FileTree> loadFileTreeInIsolate(String root, {bool useGit = true}) {
  return Isolate.run(() => loadFileTree(root, useGit: useGit));
}

/// The paths [loadFileTree] would build from, without building the tree.
///
/// Returns null when [root] is not inside a git repository or git cannot
/// be run, so callers can fall back to [listFilePaths].
Future<List<String>?> gitFilePaths(String root) async {
  try {
    final result = await Process.run('git', const [
      'ls-files',
      '-z',
      '--cached',
      '--others',
      '--exclude-standard',
    ], workingDirectory: root);
    if (result.exitCode != 0) return null;
    return (result.stdout as String)
        .split('\x00')
        .where((entry) => entry.isNotEmpty)
        .toList(growable: false);
  } on ProcessException {
    return null;
  }
}

/// Every file under [root], recursively, as slash-separated paths relative
/// to [root]. Symbolic links are not followed, and nothing under a `.git`
/// folder is listed. Unlike the git listing, this does not consult
/// `.gitignore`.
///
/// The walk is an explicit stack that prunes `.git` directories instead of
/// descending into them (a repository's `.git` can hold thousands of files
/// that would only be listed to be thrown away), and builds each relative
/// path incrementally instead of relativizing and re-splitting every file.
Future<List<String>> listFilePaths(String root) async {
  final entries = <String>[];
  final pending = <(String, String)>[(root, '')];
  while (pending.isNotEmpty) {
    final (dirPath, prefix) = pending.removeLast();
    await for (final entity in Directory(dirPath).list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name == '.git') continue;
      final relative = prefix.isEmpty ? name : '$prefix/$name';
      if (entity is File) {
        entries.add(relative);
      } else if (entity is Directory) {
        pending.add((entity.path, relative));
      }
    }
  }
  return entries;
}
