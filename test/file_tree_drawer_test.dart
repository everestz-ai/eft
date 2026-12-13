import 'package:eft/eft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 320, child: child)),
);

void main() {
  final tree = buildFileTree([
    'README.md',
    'lib/main.dart',
    'lib/src/home_page.dart',
    'lib/src/widgets/home_card.dart',
  ]);

  testWidgets('shows loading, error, and empty states', (tester) async {
    await tester.pumpWidget(
      _app(const FileTreeDrawer(onOpenFile: _noop, isLoading: true)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpWidget(
      _app(FileTreeDrawer(onOpenFile: _noop, error: Exception('boom'))),
    );
    expect(find.text('Could not list the files.'), findsOneWidget);

    await tester.pumpWidget(
      _app(const FileTreeDrawer(onOpenFile: _noop, tree: FileTree.empty())),
    );
    expect(find.text('No files to show.'), findsOneWidget);
  });

  testWidgets('search debounces, ranks, and clears back to the tree', (
    tester,
  ) async {
    FileNode? opened;
    await tester.pumpWidget(
      _app(FileTreeDrawer(tree: tree, onOpenFile: (node) => opened = node)),
    );

    await tester.enterText(find.byType(TextField), 'HOME');
    // Before the debounce fires the tree is untouched.
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('README.md'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('home_card.dart'), findsOneWidget);
    expect(find.textContaining('home_page.dart'), findsOneWidget);
    expect(find.text('README.md'), findsNothing);

    await tester.tap(find.textContaining('home_card.dart'));
    await tester.pump();
    expect(opened?.path, 'lib/src/widgets/home_card.dart');

    await tester.enterText(find.byType(TextField), 'zzz-no-match');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('No matching files.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text('README.md'), findsOneWidget);
    expect(find.text('No matching files.'), findsNothing);
  });

  testWidgets('typing does not rebuild rows before the debounce', (
    tester,
  ) async {
    var iconCalls = 0;
    Widget? iconBuilder(BuildContext context, FileNode node) {
      iconCalls++;
      return null;
    }

    await tester.pumpWidget(
      _app(
        FileTreeDrawer(
          tree: tree,
          onOpenFile: _noop,
          iconBuilder: iconBuilder,
        ),
      ),
    );
    final baseline = iconCalls;
    expect(baseline, greaterThan(0));

    await tester.enterText(find.byType(TextField), 'zzz-no-match');
    await tester.pump(const Duration(milliseconds: 40));
    expect(iconCalls, baseline);
  });

  testWidgets('controlled expansion reports toggles', (tester) async {
    Set<String>? reported;
    await tester.pumpWidget(
      _app(
        FileTreeDrawer(
          tree: tree,
          onOpenFile: _noop,
          expanded: const {},
          onExpandedChanged: (next) => reported = next,
        ),
      ),
    );

    await tester.tap(find.text('lib'));
    await tester.pump();
    expect(reported, {'lib'});
  });

  testWidgets('uncontrolled expansion starts from initialExpanded', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        FileTreeDrawer(
          tree: tree,
          onOpenFile: _noop,
          initialExpanded: const {'lib'},
        ),
      ),
    );

    expect(find.text('main.dart'), findsOneWidget);
    expect(find.text('home_page.dart'), findsNothing);
  });
}

void _noop(FileNode _) {}
