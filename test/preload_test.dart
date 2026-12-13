import 'package:eft/eft.dart';
import 'package:evicons/evicons.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('preloadFileTreeIcons warms every distinct tree icon', (
    tester,
  ) async {
    final tree = buildFileTree([
      'README.md',
      'lib/main.dart',
      'lib/src/home_page.dart',
    ]);

    await tester.runAsync(() => preloadFileTreeIcons(tree));

    final loaders = <AssetBytesLoader>{
      fileToIcon('README.md'),
      fileToIcon('main.dart'),
      fileToIcon('home_page.dart'),
      for (final name in ['lib', 'src']) ...[
        directoryToIcon(name),
        directoryToIcon(name, isExpanded: true),
      ],
    };
    for (final loader in loaders) {
      expect(
        EvIconCache.instance.image(loader, 16),
        isNotNull,
        reason: 'icon was not decoded: $loader',
      );
    }
  });

  testWidgets('preloadFileIcons warms only the given nodes', (tester) async {
    final tree = buildFileTree(['pubspec.yaml', 'Dockerfile']);
    final dockerfile = tree.files.firstWhere(
      (file) => file.name == 'Dockerfile',
    );

    await tester.runAsync(() => preloadFileIcons([dockerfile]));

    expect(
      EvIconCache.instance.image(fileToIcon('Dockerfile'), 16),
      isNotNull,
    );
    // pubspec.yaml was not in the preload set.
    expect(EvIconCache.instance.image(fileToIcon('pubspec.yaml'), 16), isNull);
  });
}
