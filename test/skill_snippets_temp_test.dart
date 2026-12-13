// Throwaway compile/behaviour check for the snippets in
// skills/eft/SKILL.md (Recipe 1). Deleted after verification.
import 'dart:io' show Directory, File;

import 'package:eft/eft.dart';
import 'package:eft/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

class _Page extends StatefulWidget {
  const new({required this.root, required this.treeFuture});

  final String root;
  final Future<FileTree> treeFuture;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  late final Future<FileTree> _tree = widget.treeFuture;
  var _showFiles = true;
  String? _openedPath;

  String _diskPath(FileNode node) =>
      p.joinAll([widget.root, ...node.path.split('/')]);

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
                  isLoading: snapshot.connectionState != ConnectionState.done,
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
                  icon: Icon(_showFiles ? Icons.folder_open : Icons.folder),
                  onPressed: () => setState(() => _showFiles = !_showFiles),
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

void main() {
  testWidgets('skill Recipe 1: load, expand, open joins root', (tester) async {
    final root = Directory.systemTemp.createTempSync('eft_skill_');
    addTearDown(() => root.deleteSync(recursive: true));
    Directory(p.join(root.path, 'lib')).createSync();
    File(p.join(root.path, 'lib', 'main.dart')).writeAsStringSync('');
    File(p.join(root.path, 'README.md')).writeAsStringSync('');

    final tree = await tester.runAsync(
      () => loadFileTree(root.path, useGit: false),
    );

    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: _Page(root: root.path, treeFuture: Future.syncValue(tree!)),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(FileTreeDrawer), findsOneWidget);
    expect(tester.getTopLeft(find.byType(FileTreeDrawer)).dy, 0);
    expect(tester.getSize(find.byType(FileTreeDrawer)).height, 700);

    await tester.tap(find.text('lib'));
    await tester.pump();
    await tester.tap(find.text('main.dart'));
    await tester.pump();
    expect(find.text(p.join(root.path, 'lib', 'main.dart')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
