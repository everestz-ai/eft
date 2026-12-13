import 'package:eft/eft.dart';

const _samplePaths = [
  'README.md',
  'pubspec.yaml',
  '.gitignore',
  'lib/main.dart',
  'lib/src/app.dart',
  'lib/src/widgets/card.dart',
  'test/app_test.dart',
];

/// On the web there is no filesystem to list, so show a sample tree.
Future<FileTree> loadExampleTree() async => buildFileTree(_samplePaths);
