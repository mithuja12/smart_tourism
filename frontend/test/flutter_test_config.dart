import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Uses the real app fonts, because the default test font is much wider and
/// reports overflows that users would never see.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Holds the animated hills still, so that pumpAndSettle can finish.
  TestWidgetsFlutterBinding.ensureInitialized()
      .platformDispatcher
      .accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
    disableAnimations: true,
  );
  final fonts =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(
        File('$fonts/$file').readAsBytes().then(ByteData.sublistView),
      );
    }
    return loader.load();
  }

  await load('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
  final mukta = FontLoader('HindMadurai');
  for (final weight in ['Regular', 'SemiBold', 'Bold']) {
    mukta.addFont(File('assets/fonts/HindMadurai-$weight.ttf')
        .readAsBytes()
        .then(ByteData.sublistView));
  }
  await mukta.load();
  await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
  await testMain();
}
