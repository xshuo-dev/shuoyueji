import 'dart:convert';
import 'dart:ui' as ui;

import 'package:between_us/shared/design/shuo_interactive_card.dart';
import 'package:between_us/shared/scenes/scene_animated_painters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('interactive card keeps a 48dp target and responds to taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: ShuoInteractiveCard(
            key: const ValueKey('ui22-card'),
            semanticLabel: '打开计划',
            onTap: () => taps++,
            child: const Text('打开计划'),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(ShuoInteractiveCard)).height, greaterThanOrEqualTo(48));
    await tester.tap(find.text('打开计划'));
    expect(taps, 1);
  });

  test('maple sprites include three distinct leaf silhouettes', () async {
    final hashes = <String>[];
    for (var shape = 0; shape < 3; shape++) {
      final image = SceneSpriteCache.maple(0, shape: shape);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      hashes.add(base64Encode(bytes!.buffer.asUint8List()));
    }
    expect(hashes.toSet().length, 3);
  });

  testWidgets('interactive card is inert without an action', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ShuoInteractiveCard(child: Text('只读卡片')),
      ),
    );
    expect(find.byType(ShuoInteractiveCard), findsOneWidget);
    await tester.tap(find.text('只读卡片'));
  });
}
