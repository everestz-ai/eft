import 'package:eft/eft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _childKey = Key('child');
const _drawerKey = Key('drawer');

Widget _split({
  double width = 800,
  bool showDrawer = true,
  TextDirection textDirection = TextDirection.ltr,
  ValueChanged<double>? onDrawerExtentChanged,
}) {
  return MaterialApp(
    home: Directionality(
      textDirection: textDirection,
      child: Scaffold(
        body: SizedBox(
          width: width,
          height: 600,
          child: FileTreeSplit(
            onDrawerExtentChanged: onDrawerExtentChanged,
            drawer: showDrawer
                ? const SizedBox(key: _drawerKey, child: Text('drawer'))
                : null,
            child: const SizedBox(key: _childKey, child: Text('child')),
          ),
        ),
      ),
    ),
  );
}

double _width(WidgetTester tester, Key key) =>
    tester.getSize(find.byKey(key)).width;

Widget _looseSplit({required bool showDrawer}) {
  // Loose parent: bounded width and height, but nothing forces the
  // split to fill them (an Align around a width-only SizedBox).
  return MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 800,
          child: FileTreeSplit(
            drawer: showDrawer
                ? const SizedBox(key: _drawerKey, child: Text('drawer'))
                : null,
            child: const SizedBox(key: _childKey, child: Text('child')),
          ),
        ),
      ),
    ),
  );
}

void main() {
  Finder divider() => find.bySemanticsLabel('Resize pane');

  testWidgets('drawer starts at the initial extent, child fills the rest', (
    tester,
  ) async {
    await tester.pumpWidget(_split());
    expect(_width(tester, _drawerKey), 280);
    // 800 total - 280 drawer; the divider overlays the boundary.
    expect(_width(tester, _childKey), 520);
  });

  testWidgets('dragging left widens, dragging right narrows', (tester) async {
    await tester.pumpWidget(_split());

    await tester.drag(divider(), const Offset(-60, 0));
    await tester.pump();
    expect(_width(tester, _drawerKey), 340);

    await tester.drag(divider(), const Offset(100, 0));
    await tester.pump();
    expect(_width(tester, _drawerKey), 240);
  });

  testWidgets('drags clamp at both minimums', (tester) async {
    await tester.pumpWidget(_split());

    await tester.drag(divider(), const Offset(2000, 0));
    await tester.pump();
    expect(_width(tester, _drawerKey), FileTreeSplit.defaultMinDrawerExtent);
    expect(_width(tester, _childKey), greaterThan(280));

    await tester.drag(divider(), const Offset(-2000, 0));
    await tester.pump();
    expect(_width(tester, _childKey), FileTreeSplit.defaultMinChildExtent);
  });

  testWidgets('extent changes are reported', (tester) async {
    double? reported;
    await tester.pumpWidget(
      _split(onDrawerExtentChanged: (extent) => reported = extent),
    );

    await tester.drag(divider(), const Offset(-40, 0));
    await tester.pump();
    expect(reported, 320);
  });

  testWidgets('window resize keeps the drawer extent', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_split(width: 800));
    await tester.drag(divider(), const Offset(-40, 0));
    await tester.pump();

    tester.view.physicalSize = const Size(1000, 600);
    await tester.pumpWidget(_split(width: 1000));
    await tester.pump();
    expect(_width(tester, _drawerKey), 320);
    expect(_width(tester, _childKey), 680);
  });

  testWidgets('too narrow clips at the minimum total instead of failing', (
    tester,
  ) async {
    await tester.pumpWidget(_split(width: 400));
    await tester.pump();
    // Built at minExtent (480) and clipped: child keeps its minimum.
    expect(_width(tester, _childKey), 280);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RTL dragging right widens the drawer', (tester) async {
    await tester.pumpWidget(_split(textDirection: TextDirection.rtl));

    await tester.drag(divider(), const Offset(60, 0));
    await tester.pump();
    expect(_width(tester, _drawerKey), 340);
  });

  testWidgets('dragging re-lays out the panes without rebuilding them', (
    tester,
  ) async {
    await tester.pumpWidget(const _DragHarness());
    await tester.pump();
    final state = tester.state<_DragHarnessState>(find.byType(_DragHarness));
    final childBuilds = state.childBuilds;
    final drawerBuilds = state.drawerBuilds;
    expect(childBuilds, greaterThan(0));
    expect(drawerBuilds, greaterThan(0));

    await tester.drag(divider(), const Offset(-60, 0));
    await tester.pump();

    // The panes took their new widths (layout changed) but their
    // widgets were identical, so neither subtree rebuilt.
    expect(_width(tester, _drawerKey), 340);
    expect(state.childBuilds, childBuilds);
    expect(state.drawerBuilds, drawerBuilds);
  });

  testWidgets('fills the bounded height in a loose parent', (tester) async {
    // Default test surface is 800x600; the Align loosens both axes.
    await tester.pumpWidget(_looseSplit(showDrawer: true));
    expect(tester.getSize(find.byType(FileTreeSplit)).height, 600);
    expect(tester.getSize(find.byKey(_drawerKey)).height, 600);
    expect(tester.getTopLeft(find.byKey(_drawerKey)).dy, 0);

    // Same size with the drawer hidden, so toggling it (and the
    // child's layout) does not jump.
    await tester.pumpWidget(_looseSplit(showDrawer: false));
    expect(tester.getSize(find.byType(FileTreeSplit)).height, 600);
    expect(tester.getSize(find.byKey(_childKey)).height, 600);
  });

  testWidgets('hidden drawer shows only the child, state preserved', (
    tester,
  ) async {
    await tester.pumpWidget(const _Harness());
    await tester.pump();

    await tester.tap(find.byKey(const Key('inc')));
    await tester.pump();
    expect(find.text('count 1'), findsOneWidget);

    // Hide and reopen the drawer; the child state must survive.
    await tester.tap(find.byKey(const Key('toggle')));
    await tester.pump();
    expect(find.byKey(_drawerKey), findsNothing);
    expect(find.text('count 1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('toggle')));
    await tester.pump();
    expect(find.byKey(_drawerKey), findsOneWidget);
    expect(find.text('count 1'), findsOneWidget);
  });
}

class _CountingPane extends StatelessWidget {
  const new({required this.onBuild, super.key});

  final VoidCallback onBuild;

  @override
  Widget build(BuildContext context) {
    onBuild();
    return const SizedBox.expand(child: Text('pane'));
  }
}

/// Pane instances are created once, so drags must not rebuild them.
class _DragHarness extends StatefulWidget {
  const new();

  @override
  State<_DragHarness> createState() => _DragHarnessState();
}

class _DragHarnessState extends State<_DragHarness> {
  int childBuilds = 0;
  int drawerBuilds = 0;

  late final Widget _child = _CountingPane(
    key: _childKey,
    onBuild: () => childBuilds++,
  );
  late final Widget _drawer = _CountingPane(
    key: _drawerKey,
    onBuild: () => drawerBuilds++,
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 600,
          child: FileTreeSplit(drawer: _drawer, child: _child),
        ),
      ),
    );
  }
}

class _Harness extends StatefulWidget {
  const new();

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  var _showDrawer = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            ElevatedButton(
              key: const Key('toggle'),
              onPressed: () => setState(() => _showDrawer = !_showDrawer),
              child: const Text('toggle'),
            ),
            Expanded(
              child: SizedBox(
                width: 800,
                child: FileTreeSplit(
                  drawer: _showDrawer
                      ? const SizedBox(key: _drawerKey, child: Text('drawer'))
                      : null,
                  child: const _Counter(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Counter extends StatefulWidget {
  const new();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var _count = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text('count $_count'),
        ElevatedButton(
          key: const Key('inc'),
          onPressed: () => setState(() => _count++),
          child: const Text('inc'),
        ),
      ],
    );
  }
}
