import 'package:eft/eft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tree = buildFileTree([
    'README.md',
    'lib/main.dart',
    'lib/src/home_page.dart',
    'lib/src/widgets/home_card.dart',
    '.gitignore',
    'test/main_test.dart',
  ]);

  List<String> names(List<FileTreeRow> rows) => [
    for (final row in rows) '${'  ' * row.depth}${row.node.name}',
  ];

  test('folders come first, then files, each sorted', () {
    expect(names(visibleFileRows(tree.nodes, const {})), [
      'lib',
      'test',
      '.gitignore',
      'README.md',
    ]);
    expect(tree.files.map((file) => file.path), [
      'lib/src/widgets/home_card.dart',
      'lib/src/home_page.dart',
      'lib/main.dart',
      'test/main_test.dart',
      '.gitignore',
      'README.md',
    ]);
    expect(tree.nodes.first.isDirectory, isTrue);
    expect(tree.nodes.first.children, isNotEmpty);
    expect(tree.files.every((file) => file.children.isEmpty), isTrue);
  });

  test('duplicate and trailing slashes collapse like posix split', () {
    final tree = buildFileTree(['a//b', 'a/b/', 'a/c/']);
    expect(tree.files.map((file) => file.path), ['a/b', 'a/c']);
  });

  test('rows descend only into open folders', () {
    final rows = visibleFileRows(tree.nodes, const {'lib', 'lib/src/widgets'});
    expect(names(rows), [
      'lib',
      '  src',
      '  main.dart',
      'test',
      '.gitignore',
      'README.md',
    ]);
    expect(rows.first.expanded, isTrue);
    expect(rows[1].expanded, isFalse);
  });

  test('node equality is by path and children', () {
    final again = buildFileTree(['lib/main.dart', 'README.md']);
    expect(again.nodes, buildFileTree(['README.md', 'lib/main.dart']).nodes);
    expect(again.hashCode, isNotNull);
  });

  test('search ranks name matches before folder matches', () async {
    final rows = await searchFileTree(tree.files, 'HOME');
    expect(rows.map((row) => (row.node.name, row.detail)), [
      ('home_card.dart', 'lib/src/widgets'),
      ('home_page.dart', 'lib/src'),
    ]);

    final inFolder = await searchFileTree(tree.files, 'widgets');
    expect(inFolder.single.node.name, 'home_card.dart');
    expect(await searchFileTree(tree.files, 'main', limit: 1), hasLength(1));
    expect((await searchFileTree(tree.files, 'readme')).single.detail, isNull);
  });

  test('a large search yields and can be cancelled', () async {
    final large = buildFileTree([
      for (var i = 0; i < 20000; i++) 'pkg${i % 50}/src/file_$i.dart',
    ]);
    var yields = 0;
    final rows = await searchFileTree(
      large.files,
      'nothing matches this',
      cancelled: () => ++yields > 2,
    );
    expect(rows, isEmpty);
    expect(yields, 3);
  });
}
