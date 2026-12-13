import 'dart:ui' show PointerDeviceKind;

import 'package:eft/eft.dart';
import 'package:evicons/evicons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Harness extends StatefulWidget {
  const new({required this.tree, this.iconBuilder});

  final FileTree tree;
  final FileIconBuilder? iconBuilder;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  var _expanded = <String>{};
  FileNode? opened;

  void _toggle(FileNode node) => setState(
    () => _expanded = _expanded.contains(node.path)
        ? _expanded.difference({node.path})
        : _expanded.union({node.path}),
  );

  void _open(FileNode node) => setState(() => opened = node);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: FileTreeView(
          rows: visibleFileRows(widget.tree.nodes, _expanded),
          iconBuilder: widget.iconBuilder,
          onToggle: _toggle,
          onOpenFile: _open,
        ),
      ),
    );
  }
}

/// Rows and callbacks are stable instances here, so a rebuild that does
/// not change them should not re-invoke the icon builder at all.
class _CountingHarness extends StatefulWidget {
  const new({required this.tree});

  final FileTree tree;

  @override
  State<_CountingHarness> createState() => _CountingHarnessState();
}

class _CountingHarnessState extends State<_CountingHarness> {
  late final List<FileTreeRow> rows = visibleFileRows(
    widget.tree.nodes,
    const {},
  );
  int iconCalls = 0;

  Widget? _buildIcon(BuildContext context, FileNode node) {
    iconCalls++;
    return null;
  }

  void _toggle(FileNode node) {}

  void _open(FileNode node) {}

  void _rebuild() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: FileTreeView(
                rows: rows,
                onToggle: _toggle,
                onOpenFile: _open,
                iconBuilder: _buildIcon,
              ),
            ),
            TextButton(onPressed: _rebuild, child: const Text('rebuild')),
          ],
        ),
      ),
    );
  }
}

/// Same rows as [_CountingHarness] but with fresh tap closures on every
/// build, as callers typically write them inline.
class _FreshCallbackHarness extends StatefulWidget {
  const new({required this.tree});

  final FileTree tree;

  @override
  State<_FreshCallbackHarness> createState() => _FreshCallbackHarnessState();
}

class _FreshCallbackHarnessState extends State<_FreshCallbackHarness> {
  late final List<FileTreeRow> rows = visibleFileRows(
    widget.tree.nodes,
    const {},
  );
  int iconCalls = 0;
  String? opened;

  Widget? _buildIcon(BuildContext context, FileNode node) {
    iconCalls++;
    return null;
  }

  void _rebuild() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: FileTreeView(
                rows: rows,
                onToggle: (node) {},
                onOpenFile: (node) => setState(() => opened = node.path),
                iconBuilder: _buildIcon,
              ),
            ),
            TextButton(onPressed: _rebuild, child: const Text('rebuild')),
          ],
        ),
      ),
    );
  }
}

void main() {
  final tree = buildFileTree([
    'README.md',
    'lib/main.dart',
    'lib/src/home_page.dart',
  ]);

  testWidgets('folders expand and files open', (tester) async {
    await tester.pumpWidget(_Harness(tree: tree));

    // Collapsed: children are not built.
    expect(find.text('main.dart'), findsNothing);
    expect(find.text('lib'), findsOneWidget);

    await tester.tap(find.text('lib'));
    await tester.pump();
    expect(find.text('main.dart'), findsOneWidget);
    expect(find.text('src'), findsOneWidget);
    expect(find.text('home_page.dart'), findsNothing);

    await tester.tap(find.text('main.dart'));
    await tester.pump();
    final state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.opened?.path, 'lib/main.dart');

    // Tapping the folder again collapses it.
    await tester.tap(find.text('lib'));
    await tester.pump();
    expect(find.text('main.dart'), findsNothing);
  });

  testWidgets('iconBuilder overrides the default file icon', (tester) async {
    const marker = Key('custom-icon');
    await tester.pumpWidget(
      _Harness(
        tree: tree,
        iconBuilder: (context, node) =>
            node.isDirectory ? null : const Icon(Icons.star, key: marker),
      ),
    );

    await tester.tap(find.text('lib'));
    await tester.pump();
    // Both files use the custom icon; the folder keeps its chevron
    // twisty and its default evicon.
    expect(find.byKey(marker), findsNWidgets(2));
    expect(find.byIcon(Icons.chevron_right), findsNWidgets(2));
  });

  testWidgets('default icons come from evicons by name', (tester) async {
    Finder evIcon(AssetBytesLoader loader) => find.byWidgetPredicate(
      (widget) => widget is EvIcon && widget.icon == loader,
    );

    await tester.pumpWidget(_Harness(tree: tree));
    expect(evIcon(directoryToIcon('lib')), findsOneWidget);
    expect(evIcon(fileToIcon('README.md')), findsOneWidget);

    await tester.tap(find.text('lib'));
    await tester.pump();
    // Expanded folders use the open variant; files resolve by name.
    expect(evIcon(directoryToIcon('lib', isExpanded: true)), findsOneWidget);
    expect(evIcon(fileToIcon('main.dart')), findsOneWidget);
  });

  testWidgets('unchanged rows are not rebuilt, hover included', (
    tester,
  ) async {
    await tester.pumpWidget(_CountingHarness(tree: tree));
    final state = tester.state<_CountingHarnessState>(
      find.byType(_CountingHarness),
    );
    final baseline = state.iconCalls;
    expect(baseline, greaterThan(0));

    // A parent rebuild with identical rows/callbacks rebuilds no row.
    await tester.tap(find.text('rebuild'));
    await tester.pump();
    expect(state.iconCalls, baseline);

    // Hovering (and moving between rows) repaints only the background.
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await gesture.addPointer(location: tester.getCenter(find.text('lib')));
    await tester.pump();
    expect(state.iconCalls, baseline);

    await gesture.moveTo(tester.getCenter(find.text('README.md')));
    await tester.pump();
    expect(state.iconCalls, baseline);

    await gesture.removePointer();
    await tester.pump();
    expect(state.iconCalls, baseline);
  });

  testWidgets('a runtime textStyle change re-resolves row styles', (
    tester,
  ) async {
    Widget app(double fontSize) => MaterialApp(
      home: Scaffold(
        body: FileTreeView(
          rows: visibleFileRows(tree.nodes, const {}),
          textStyle: TextStyle(fontSize: fontSize),
        ),
      ),
    );
    double nameFontSize() =>
        tester.widget<Text>(find.byType(Text).first).style!.fontSize!;

    await tester.pumpWidget(app(20));
    expect(nameFontSize(), 20);

    await tester.pumpWidget(app(30));
    expect(nameFontSize(), 30);
  });

  testWidgets('search rows show the folder as detail', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FileTreeView(
            rows: await searchFileTree(tree.files, 'home'),
            onOpenFile: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('home_page.dart  lib/src'), findsOneWidget);
  });

  testWidgets('a file and folder can share a path', (tester) async {
    final collisionTree = buildFileTree(['a', 'a/b']);
    await tester.pumpWidget(_Harness(tree: collisionTree));

    // Folders come first, so the first 'a' is the folder.
    expect(find.text('a'), findsNWidgets(2));
    await tester.tap(find.text('a').first);
    await tester.pump();
    expect(find.text('b'), findsOneWidget);

    await tester.tap(find.text('a').last);
    await tester.pump();
    final state = tester.state<_HarnessState>(find.byType(_Harness));
    expect(state.opened?.path, 'a');
    expect(state.opened?.isDirectory, isFalse);
  });

  testWidgets('fresh tap closures keep cached rows', (tester) async {
    await tester.pumpWidget(_FreshCallbackHarness(tree: tree));
    final state = tester.state<_FreshCallbackHarnessState>(
      find.byType(_FreshCallbackHarness),
    );
    final baseline = state.iconCalls;
    expect(baseline, greaterThan(0));

    // The parent rebuilds with new onOpenFile/onToggle closures. Rows
    // must survive, and taps must still reach the newest closure.
    await tester.tap(find.text('rebuild'));
    await tester.pump();
    expect(state.iconCalls, baseline);

    await tester.tap(find.text('README.md'));
    await tester.pump();
    expect(state.opened, 'README.md');
    expect(state.iconCalls, baseline);
  });

  testWidgets('same-path file and folder rows stay cached', (tester) async {
    final collisionTree = buildFileTree(['a', 'a/b']);
    await tester.pumpWidget(_CountingHarness(tree: collisionTree));
    final state = tester.state<_CountingHarnessState>(
      find.byType(_CountingHarness),
    );
    final baseline = state.iconCalls;
    expect(baseline, 2);

    // Both rows are keyed by the same path but have different kinds.
    // A parent rebuild must not make them evict each other.
    await tester.tap(find.text('rebuild'));
    await tester.pump();
    expect(state.iconCalls, baseline);
  });
}
