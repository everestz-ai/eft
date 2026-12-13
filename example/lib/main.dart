import 'dart:async';

import 'package:eft/eft.dart';
import 'package:evicons/evicons.dart';
import 'package:material_ui/material_ui.dart';

import 'load_tree.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Warm the generic file/folder icons so they paint in the first frame.
  await EvIconCache.instance.preload(EvIconCache.common);
  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'eft example',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: const ExamplePage(),
    );
  }
}

class ExamplePage extends StatefulWidget {
  const ExamplePage({super.key});

  @override
  State<ExamplePage> createState() => _ExamplePageState();
}

class _ExamplePageState extends State<ExamplePage> {
  var _showDrawer = true;
  String? _opened;

  late final Future<FileTree> _tree = _loadTree();

  Future<FileTree> _loadTree() async {
    final tree = await loadExampleTree();
    // Warm the tree's own icons (generic + per-name) without delaying
    // the first frame; rows paint them as soon as they appear.
    unawaited(preloadFileTreeIcons(tree));
    return tree;
  }

  @override
  Widget build(BuildContext context) {
    // No Scaffold appBar: it would cap the drawer at the body height,
    // leaving a strip across the top of the window. The toolbar lives
    // in the child pane instead, so the drawer runs the full height
    // of the window, from the top edge to the bottom.
    return Scaffold(
      body: FileTreeSplit(
        drawer: _showDrawer
            ? FutureBuilder<FileTree>(
                future: _tree,
                builder: (context, snapshot) => FileTreeDrawer(
                  tree: snapshot.data,
                  isLoading: snapshot.connectionState != ConnectionState.done,
                  error: snapshot.error,
                  onOpenFile: (node) => setState(() => _opened = node.path),
                  action: IconButton(
                    tooltip: 'Hide files',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => setState(() => _showDrawer = false),
                  ),
                ),
              )
            : null,
        child: Column(
          children: [
            AppBar(
              title: const Text('eft example'),
              actions: [
                IconButton(
                  tooltip: _showDrawer ? 'Hide files' : 'Show files',
                  icon: EvIcon(
                    _showDrawer
                        ? MaterialIcons.folder_open
                        : MaterialIcons.folder,
                  ),
                  onPressed: () => setState(() => _showDrawer = !_showDrawer),
                ),
              ],
            ),
            Expanded(child: _ContentPane(opened: _opened)),
          ],
        ),
      ),
    );
  }
}

/// The pane beside the drawer. Its counter proves the split keeps the
/// child's state when the drawer opens, closes, or is resized.
class _ContentPane extends StatefulWidget {
  const _ContentPane({this.opened});

  final String? opened;

  @override
  State<_ContentPane> createState() => _ContentPaneState();
}

class _ContentPaneState extends State<_ContentPane> {
  var _count = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.opened ?? 'Pick a file in the drawer',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          Text('Interactions kept while resizing: $_count'),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () => setState(() => _count++),
            child: const Text('Tap me, then drag the divider'),
          ),
        ],
      ),
    );
  }
}
