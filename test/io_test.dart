import 'dart:io';

import 'package:eft/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Future<bool> _gitAvailable() async {
  try {
    final result = await Process.run('git', ['--version']);
    return result.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

Future<void> _git(Directory root, List<String> args) async {
  final result = await Process.run('git', args, workingDirectory: root.path);
  expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
}

void main() {
  late Directory root;
  late Directory lib;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('eft_io_test');
    lib = Directory(p.join(root.path, 'lib'))..createSync(recursive: true);
    File(p.join(lib.path, 'main.dart')).writeAsStringSync('void main() {}');
    File(p.join(root.path, 'README.md')).writeAsStringSync('# hi');
    final gitDir = Directory(p.join(root.path, '.git', 'objects'))
      ..createSync(recursive: true);
    File(p.join(gitDir.path, 'blob')).writeAsStringSync('x');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('listFilePaths walks the folder and skips .git', () async {
    Directory(p.join(root.path, 'a', 'b')).createSync(recursive: true);
    File(
      p.join(root.path, 'a', 'b', 'deep.dart'),
    ).writeAsStringSync('// deep');
    final paths = await listFilePaths(root.path);
    expect(paths, containsAll(['README.md', 'lib/main.dart', 'a/b/deep.dart']));
    expect(paths.any((path) => path.contains('.git')), isFalse);
  });

  test('loadFileTree with useGit false lists the folder', () async {
    final tree = await loadFileTree(root.path, useGit: false);
    // Folders come before files in tree order.
    expect(tree.files.map((file) => file.path), ['lib/main.dart', 'README.md']);
    expect(tree.nodes.first.name, 'lib');
  });

  test('loadFileTreeInIsolate builds the same tree', () async {
    final expected = await loadFileTree(root.path, useGit: false);
    final actual = await loadFileTreeInIsolate(root.path, useGit: false);
    expect(
      actual.files.map((file) => file.path),
      expected.files.map((file) => file.path),
    );
    expect(actual.nodes.map((node) => node.path), [
      for (final node in expected.nodes) node.path,
    ]);
  });

  test('git listing respects .gitignore', () async {
    if (!await _gitAvailable()) return;

    await _git(root, ['init', '-q']);
    File(p.join(root.path, '.gitignore')).writeAsStringSync('ignored.dart\n');
    File(p.join(root.path, 'ignored.dart')).writeAsStringSync('// no');
    await _git(root, ['add', 'README.md', '.gitignore']);
    await _git(root, ['add', 'lib/main.dart']);

    final tracked = await gitFilePaths(root.path);
    expect(tracked, isNotNull);
    expect(tracked, containsAll(['README.md', 'lib/main.dart', '.gitignore']));
    expect(tracked, isNot(contains('ignored.dart')));

    final tree = await loadFileTree(root.path);
    expect(tree.files.map((file) => file.path), contains('lib/main.dart'));
    expect(
      tree.files.map((file) => file.path),
      isNot(contains('ignored.dart')),
    );
  });
}
